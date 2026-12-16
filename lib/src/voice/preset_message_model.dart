import 'dart:convert';

import 'language_detector.dart';

/// Describes which lifelike female voice tier produced or plays the reminder.
enum VoiceSynthesisTier {
  /// Bundled 24 kHz studio neural `Kore` female `.wav` asset (100% offline).
  bundledKoreNeural,

  /// Pre-synthesized and locally cached 24 kHz studio neural `Kore` `.wav` (offline after save).
  cachedKoreNeural,

  /// 100% offline on-device enhanced/neural female speech synthesizer matched to locale.
  onDeviceFemaleNeural,
}

extension VoiceSynthesisTierLabels on VoiceSynthesisTier {
  String get label {
    switch (this) {
      case VoiceSynthesisTier.bundledKoreNeural:
        return 'Lifelike Female Neural Voice (Kore · Bundled Offline)';
      case VoiceSynthesisTier.cachedKoreNeural:
        return 'Lifelike Female Neural Voice (Kore · Cached Offline)';
      case VoiceSynthesisTier.onDeviceFemaleNeural:
        return 'On-Device Native Female Voice (100% Offline)';
    }
  }
}

class PresetMessageValidationResult {
  const PresetMessageValidationResult._({
    required this.isValid,
    required this.sanitizedMessage,
    this.errorMessage,
  });

  factory PresetMessageValidationResult.valid(String sanitized) =>
      PresetMessageValidationResult._(
        isValid: true,
        sanitizedMessage: sanitized,
      );

  factory PresetMessageValidationResult.invalid(String error) =>
      PresetMessageValidationResult._(
        isValid: false,
        sanitizedMessage: '',
        errorMessage: error,
      );

  final bool isValid;
  final String sanitizedMessage;
  final String? errorMessage;
}

/// Immutable draft/saved item for Rousegrid's multi-textbox preset spoken
/// reminder message list.
class PresetMessageEntry {
  const PresetMessageEntry({
    required this.id,
    required this.text,
  });

  final String id;
  final String text;

  PresetMessageEntry copyWith({String? text}) {
    return PresetMessageEntry(
      id: id,
      text: text ?? this.text,
    );
  }
}

class PresetMessageModel {
  const PresetMessageModel._();

  /// Maximum allowed preset reminder length (keeps iOS AlarmKit clips under ~30s
  /// and prevents synthesis memory exhaustion).
  static const int maxCharacters = 280;

  /// Hard ceiling on total saved/draft `'Preset Spoken Reminder Messages'`.
  static const int maxPresetMessages = 88;

  /// Default wake-up reminder matching bundled `assets/audio/preset_en_kore.wav`.
  static const String defaultEnglishCoffeeMessage =
      'Good morning. Please do not drink coffee first thing after waking up. '
      'Drink a glass of water first.';

  /// Mandarin example matching bundled `assets/audio/preset_zh_kore.wav`.
  static const String defaultMandarinCoffeeMessage =
      '早上好。刚睡醒请先不要喝咖啡，先喝一杯温水。';

  static const String bundledEnglishAsset = 'assets/audio/preset_en_kore.wav';
  static const String bundledMandarinAsset = 'assets/audio/preset_zh_kore.wav';

  /// Normalizes internal whitespace and trims outer whitespace for validation and cache lookup.
  static String normalize(String raw) {
    final withoutControls = raw.replaceAll(
      RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'),
      ' ',
    );
    return withoutControls.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Validates user textbox input before saving or previewing speech.
  static PresetMessageValidationResult validate(
    String raw, {
    bool isAdditionalEntry = false,
  }) {
    final sanitized = normalize(raw);
    if (sanitized.isEmpty) {
      return PresetMessageValidationResult.invalid(
        isAdditionalEntry
            ? 'Enter a wake-up reminder message before saving or previewing, or tap Delete to remove this textbox.'
            : 'Enter a wake-up reminder message before saving or previewing.',
      );
    }
    if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(sanitized)) {
      return PresetMessageValidationResult.invalid(
        'Include at least one spoken word or number in your reminder message.',
      );
    }
    if (sanitized.runes.length > maxCharacters) {
      return PresetMessageValidationResult.invalid(
        'Keep your reminder message within $maxCharacters characters '
        '(currently ${sanitized.runes.length}).',
      );
    }
    return PresetMessageValidationResult.valid(sanitized);
  }

  /// Resolves a bundled 100% lifelike `Kore` female `.wav` asset path when the
  /// normalized message matches one of the built-in presets.
  static String? bundledKoreAssetFor(String message) {
    final normalized = normalize(message);
    if (normalized.toLowerCase() ==
        normalize(defaultEnglishCoffeeMessage).toLowerCase()) {
      return bundledEnglishAsset;
    }
    if (normalized == normalize(defaultMandarinCoffeeMessage)) {
      return bundledMandarinAsset;
    }
    return null;
  }

  /// Computes a deterministic zero-PII FNV-1a 64-bit hex cache filename for
  /// (`bcp47Tag`, `normalizedMessage`).
  static String cacheFilenameFor({
    required String message,
    required DetectedLanguage language,
  }) {
    final normalized = normalize(message);
    final payload = utf8.encode('${language.bcp47Tag}|$normalized');
    BigInt hash = BigInt.parse('cbf29ce484222325', radix: 16);
    final BigInt prime = BigInt.parse('100000001b3', radix: 16);
    final BigInt mask64 = BigInt.parse('ffffffffffffffff', radix: 16);
    for (final byte in payload) {
      hash = (hash ^ BigInt.from(byte)) & mask64;
      hash = (hash * prime) & mask64;
    }
    final safeTag = language.bcp47Tag.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final hex = hash.toRadixString(16).padLeft(16, '0');
    return 'kore_${safeTag}_$hex.wav';
  }

  /// Encodes a list of validated preset messages to compact JSON for storage
  /// (capped at [maxPresetMessages]).
  static String encodeMessagesJson(List<String> messages) {
    if (messages.length <= maxPresetMessages) {
      return jsonEncode(messages);
    }
    return jsonEncode(messages.take(maxPresetMessages).toList());
  }

  /// Decodes a persisted JSON array of preset messages, returning at most
  /// [maxPresetMessages] valid normalized entries (or an empty list if malformed).
  static List<String> decodeMessagesJson(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const <String>[];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return const <String>[];
      final valid = <String>[];
      for (final item in decoded) {
        if (item is String) {
          final check = validate(item);
          if (check.isValid) {
            valid.add(check.sanitizedMessage);
            if (valid.length >= maxPresetMessages) {
              break;
            }
          }
        }
      }
      return valid;
    } catch (_) {
      return const <String>[];
    }
  }
}
