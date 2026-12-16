import 'package:flutter/foundation.dart';

import '../voice/preset_message_model.dart';

/// Canonical Markdown title, filename, and bidirectional codec for Feature 13:
/// `'Markdown Notes Folder & Live Sync'` (`Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md`).
class PresetMarkdownCodec {
  const PresetMarkdownCodec._();

  static const String canonicalDocumentTitle =
      'Rousegrid_Alarm_Preset_Spoken_Reminder_Message';
  static const String canonicalFileName =
      'Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md';

  /// Default sub-second (`< 1,000 ms`) bidirectional live sync polling interval.
  static const int livePollIntervalMs = 500;

  /// Serializes Rousegrid's ordered list of saved `'Preset Spoken Reminder Message'`
  /// entries into clean, human-editable Markdown with YAML frontmatter.
  static String serializeMessages(
    List<String> messages, {
    int activeIndex = 0,
    DateTime? updatedAt,
  }) {
    final cleaned = <String>[];
    for (final raw in messages) {
      final norm = PresetMessageModel.normalize(raw);
      if (norm.isNotEmpty) {
        cleaned.add(norm);
        if (cleaned.length >= PresetMessageModel.maxPresetMessages) {
          break;
        }
      }
    }
    if (cleaned.isEmpty) {
      cleaned.add(PresetMessageModel.defaultEnglishCoffeeMessage);
    }
    final clampedActive = activeIndex.clamp(0, cleaned.length - 1);

    final stamp = (updatedAt ?? DateTime.now()).toUtc().toIso8601String();
    final buf = StringBuffer()
      ..writeln('---')
      ..writeln('title: $canonicalDocumentTitle')
      ..writeln('app: Rousegrid')
      ..writeln('schema_version: 1')
      ..writeln('active_index: $clampedActive')
      ..writeln('message_count: ${cleaned.length}')
      ..writeln('updated_at: $stamp')
      ..writeln('---')
      ..writeln()
      ..writeln('# $canonicalDocumentTitle')
      ..writeln();

    for (final msg in cleaned) {
      final singleLine = msg.replaceAll(RegExp(r'\s*\n+\s*'), ' ').trim();
      buf.writeln('- $singleLine');
    }
    return buf.toString();
  }

  /// Extracts the zero-based `active_index` from YAML frontmatter if present.
  static int? parseActiveIndex(String rawMarkdown) {
    final normalized = rawMarkdown
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    if (!normalized.startsWith('---\n')) return null;
    final endIdx = normalized.indexOf('\n---\n', 4);
    if (endIdx == -1) return null;
    final frontmatter = normalized.substring(4, endIdx);
    final match = RegExp(
      r'^active_index:\s*(\d+)\s*$',
      multiLine: true,
    ).firstMatch(frontmatter);
    if (match == null) return null;
    return int.tryParse(match.group(1) ?? '');
  }

  /// Parses an externally edited or cloud-synced Markdown document back into
  /// Rousegrid's ordered list of `'Preset Spoken Reminder Message'` strings.
  ///
  /// Accepts:
  /// - Bullet list items (`- ...`, `* ...`, `+ ...`)
  /// - Numbered list items (`1. ...`, `2) ...`)
  /// - Plain paragraphs separated by blank lines when no list markers are used
  static List<String> parseMessages(String rawMarkdown) {
    if (rawMarkdown.trim().isEmpty) return const <String>[];

    final normalizedNewlines = rawMarkdown
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    String body = normalizedNewlines;

    // Strip optional leading YAML frontmatter (`--- ... ---`).
    if (body.startsWith('---\n')) {
      final endIdx = body.indexOf('\n---\n', 4);
      if (endIdx != -1) {
        body = body.substring(endIdx + 5);
      } else if (body.endsWith('\n---')) {
        return const <String>[];
      }
    }

    // Strip HTML comments (`<!-- ... -->`).
    body = body.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

    final lines = body.split('\n');
    final listItems = <String>[];
    final paragraphLines = <String>[];
    final paragraphBlocks = <String>[];

    final bulletRegex = RegExp(r'^\s*(?:[-*+]|\d+[.)])\s+(.+)$');
    final checkboxPrefixRegex = RegExp(r'^\[[ xX]\]\s+');

    void flushParagraph() {
      if (paragraphLines.isEmpty) return;
      final joined = paragraphLines.join(' ').trim();
      paragraphLines.clear();
      if (joined.isNotEmpty) {
        paragraphBlocks.add(joined);
      }
    }

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) {
        flushParagraph();
        continue;
      }
      // Ignore Markdown headings (`# Rousegrid_Alarm_Preset_Spoken_Reminder_Message`, `## ...`)
      // and horizontal rules (`---`, `***`).
      if (trimmed.startsWith('#') ||
          RegExp(r'^(?:---+|\*\*\*+|___+)$').hasMatch(trimmed)) {
        flushParagraph();
        continue;
      }

      final bulletMatch = bulletRegex.firstMatch(rawLine);
      if (bulletMatch != null) {
        flushParagraph();
        var itemText = (bulletMatch.group(1) ?? '').trim();
        itemText = itemText.replaceFirst(checkboxPrefixRegex, '').trim();
        if (itemText.isNotEmpty) {
          listItems.add(itemText);
        }
      } else {
        paragraphLines.add(trimmed);
      }
    }
    flushParagraph();

    final rawCandidates = listItems.isNotEmpty ? listItems : paragraphBlocks;
    final sanitizedOut = <String>[];
    for (final candidate in rawCandidates) {
      var clean = PresetMessageModel.normalize(candidate);
      if (clean.isEmpty) continue;
      if (clean.runes.length > PresetMessageModel.maxCharacters) {
        clean = String.fromCharCodes(
          clean.runes.take(PresetMessageModel.maxCharacters),
        ).trim();
      }
      if (clean.isNotEmpty) {
        sanitizedOut.add(clean);
        if (sanitizedOut.length >= PresetMessageModel.maxPresetMessages) {
          break;
        }
      }
    }
    return List<String>.unmodifiable(sanitizedOut);
  }
}

/// Live status snapshot of Rousegrid's `'Markdown Notes Folder & Live Sync'` engine.
class MarkdownSyncStatus {
  const MarkdownSyncStatus({
    this.activeFolderLabel = defaultFolderLabel,
    this.fileName = PresetMarkdownCodec.canonicalFileName,
    this.isCustomFolder = false,
    this.isLiveSyncActive = true,
    this.pollIntervalMs = PresetMarkdownCodec.livePollIntervalMs,
    this.lastPollMicros = 0,
    this.lastSyncedEpochMs,
    this.markdownContent,
    this.warningMessage,
  });

  static const String defaultFolderLabel =
      'Documents (Default Device Documents Folder)';

  final String activeFolderLabel;
  final String fileName;
  final bool isCustomFolder;
  final bool isLiveSyncActive;
  final int pollIntervalMs;
  final int lastPollMicros;
  final int? lastSyncedEpochMs;
  final String? markdownContent;
  final String? warningMessage;

  factory MarkdownSyncStatus.fromNativeMap(Map<String, dynamic>? map) {
    if (map == null || map.isEmpty) {
      return const MarkdownSyncStatus();
    }
    final rawFolder = (map['activeFolderLabel'] as String?)?.trim() ?? '';
    final rawFile = (map['fileName'] as String?)?.trim() ?? '';
    return MarkdownSyncStatus(
      activeFolderLabel: rawFolder.isNotEmpty ? rawFolder : defaultFolderLabel,
      fileName: rawFile.isNotEmpty
          ? rawFile
          : PresetMarkdownCodec.canonicalFileName,
      isCustomFolder: (map['isCustomFolder'] as bool?) ?? false,
      isLiveSyncActive: (map['isLiveSyncActive'] as bool?) ?? true,
      pollIntervalMs:
          ((map['pollIntervalMs'] as num?)?.toInt() ??
                  PresetMarkdownCodec.livePollIntervalMs)
              .clamp(100, 999),
      lastPollMicros: ((map['lastPollMicros'] as num?)?.toInt() ?? 0).clamp(
        0,
        999999999,
      ),
      lastSyncedEpochMs: (map['lastSyncedEpochMs'] as num?)?.toInt(),
      markdownContent: map['markdownContent'] as String?,
      warningMessage: (map['warningMessage'] as String?)?.trim(),
    );
  }

  MarkdownSyncStatus copyWith({
    String? activeFolderLabel,
    String? fileName,
    bool? isCustomFolder,
    bool? isLiveSyncActive,
    int? pollIntervalMs,
    int? lastPollMicros,
    int? lastSyncedEpochMs,
    String? markdownContent,
    String? warningMessage,
    bool clearWarning = false,
  }) {
    return MarkdownSyncStatus(
      activeFolderLabel: activeFolderLabel ?? this.activeFolderLabel,
      fileName: fileName ?? this.fileName,
      isCustomFolder: isCustomFolder ?? this.isCustomFolder,
      isLiveSyncActive: isLiveSyncActive ?? this.isLiveSyncActive,
      pollIntervalMs: pollIntervalMs ?? this.pollIntervalMs,
      lastPollMicros: lastPollMicros ?? this.lastPollMicros,
      lastSyncedEpochMs: lastSyncedEpochMs ?? this.lastSyncedEpochMs,
      markdownContent: markdownContent ?? this.markdownContent,
      warningMessage: clearWarning
          ? null
          : (warningMessage ?? this.warningMessage),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MarkdownSyncStatus &&
          other.activeFolderLabel == activeFolderLabel &&
          other.fileName == fileName &&
          other.isCustomFolder == isCustomFolder &&
          other.isLiveSyncActive == isLiveSyncActive &&
          other.pollIntervalMs == pollIntervalMs &&
          other.lastPollMicros == lastPollMicros &&
          other.lastSyncedEpochMs == lastSyncedEpochMs &&
          other.markdownContent == markdownContent &&
          other.warningMessage == warningMessage;

  @override
  int get hashCode => Object.hash(
    activeFolderLabel,
    fileName,
    isCustomFolder,
    isLiveSyncActive,
    pollIntervalMs,
    lastPollMicros,
    lastSyncedEpochMs,
    markdownContent,
    warningMessage,
  );
}

bool normalizedMessageListsEqual(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  return listEquals(
    a.map(PresetMessageModel.normalize).toList(),
    b.map(PresetMessageModel.normalize).toList(),
  );
}
