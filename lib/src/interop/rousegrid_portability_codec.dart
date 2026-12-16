import 'dart:convert';

import '../alarm/alarm_output_mode.dart';
import '../alarm/alert_time_limit_model.dart';
import '../alarm/daily_alarm_schedule_model.dart';
import '../voice/preset_message_model.dart';
import 'preset_markdown_codec.dart';

/// Parsed, schema-validated snapshot restored from an offline Rousegrid backup
/// (`.json` bundle or `.md` Markdown preset file).
class RousegridPortabilitySnapshot {
  const RousegridPortabilitySnapshot({
    required this.presetMessages,
    this.activePresetIndex,
    this.dailySchedule,
    this.maxAlertMinutes,
    this.alarmOutputMode,
    this.themeModeName,
  });

  final List<String> presetMessages;
  final int? activePresetIndex;
  final DailyAlarmSchedule? dailySchedule;
  final int? maxAlertMinutes;
  final AlarmOutputMode? alarmOutputMode;
  final String? themeModeName;
}

/// Zero-PII offline portability serializer and parser for Rousegrid's
/// `'Offline Data Portability'` setting.
///
/// Never exports or imports API keys, credentials, hardware identifiers, or
/// local filesystem paths. Enforces a strict `2 MB` payload ceiling on import.
class RousegridPortabilityCodec {
  const RousegridPortabilityCodec._();

  static const int currentSchemaVersion = 1;
  static const String canonicalBackupFileName = 'rousegrid-backup.json';
  static const int maxImportBytes = 2 * 1024 * 1024;

  static String encodeBackupJson({
    required List<String> savedMessages,
    int activePresetIndex = 0,
    required DailyAlarmSchedule dailySchedule,
    required int maxAlertMinutes,
    required AlarmOutputMode alarmOutputMode,
    required String themeModeName,
  }) {
    final cleanMessages = <String>[
      for (final m in savedMessages)
        if (PresetMessageModel.validate(m).isValid)
          PresetMessageModel.normalize(m),
    ];
    final cappedMessages =
        cleanMessages.length > PresetMessageModel.maxPresetMessages
        ? cleanMessages.take(PresetMessageModel.maxPresetMessages).toList()
        : cleanMessages;
    final effectiveMessages = cappedMessages.isEmpty
        ? const <String>[PresetMessageModel.defaultEnglishCoffeeMessage]
        : cappedMessages;
    final clampedActive = activePresetIndex.clamp(
      0,
      effectiveMessages.length - 1,
    );

    final scheduleJson =
        jsonDecode(dailySchedule.toStorageJson()) as Map<String, dynamic>;

    final payload = <String, dynamic>{
      'schemaVersion': currentSchemaVersion,
      'app': 'Rousegrid',
      'packageName': 'com.crispvanelabs.rousegrid',
      'zeroPii': true,
      'activePresetIndex': clampedActive,
      'presetMessages': effectiveMessages,
      'markdownMirror': PresetMarkdownCodec.serializeMessages(
        effectiveMessages,
        activeIndex: clampedActive,
      ),
      'dailySchedule': scheduleJson,
      'maxAlertMinutes': maxAlertMinutes.clamp(
        AlertTimeLimitModel.minMinutes,
        AlertTimeLimitModel.maxMinutes,
      ),
      'alarmOutputMode': alarmOutputMode.storageValue,
      'themeMode':
          (themeModeName == 'light' ||
              themeModeName == 'dark' ||
              themeModeName == 'system')
          ? themeModeName
          : 'system',
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Parses either a Rousegrid `.json` offline backup bundle or a
  /// `Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md` Markdown document.
  ///
  /// Throws [FormatException] when the payload is empty, exceeds [maxImportBytes],
  /// or contains no valid preset reminder messages.
  static RousegridPortabilitySnapshot decodeImportPayload(String rawText) {
    final byteLen = utf8.encode(rawText).length;
    if (byteLen > maxImportBytes) {
      throw const FormatException(
        'Backup file exceeds the 2 MB safety limit.',
      );
    }
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Selected backup file is empty.');
    }

    if (trimmed.startsWith('{')) {
      final dynamic decoded = jsonDecode(trimmed);
      if (decoded is! Map) {
        throw const FormatException('Backup JSON root must be an object.');
      }
      final map = decoded.map((k, v) => MapEntry(k.toString(), v));

      final schemaRaw = map['schemaVersion'];
      if (schemaRaw is int && schemaRaw > currentSchemaVersion) {
        throw FormatException(
          'Unsupported backup schema version ($schemaRaw).',
        );
      }

      final messages = <String>[];
      final rawList = map['presetMessages'];
      if (rawList is List) {
        for (final item in rawList) {
          if (item is String) {
            final check = PresetMessageModel.validate(item);
            if (check.isValid) {
              if (messages.length >= PresetMessageModel.maxPresetMessages) {
                throw const FormatException(
                  'Backup exceeds the maximum of 88 Preset Spoken Reminder Messages.',
                );
              }
              messages.add(check.sanitizedMessage);
            }
          }
        }
      }
      if (messages.isEmpty && map['markdownMirror'] is String) {
        messages.addAll(
          PresetMarkdownCodec.parseMessages(map['markdownMirror'] as String),
        );
      }
      if (messages.isEmpty) {
        throw const FormatException(
          'Backup JSON does not contain any valid preset reminder messages.',
        );
      }

      DailyAlarmSchedule? schedule;
      final rawSchedule = map['dailySchedule'];
      if (rawSchedule is Map) {
        schedule = DailyAlarmSchedule.fromStorageJson(
          jsonEncode(rawSchedule.map((k, v) => MapEntry(k.toString(), v))),
        );
      } else if (rawSchedule is String && rawSchedule.trim().isNotEmpty) {
        schedule = DailyAlarmSchedule.fromStorageJson(rawSchedule);
      }

      int? maxMinutes;
      final rawLimit = map['maxAlertMinutes'];
      if (rawLimit != null) {
        final check = AlertTimeLimitModel.validateDigits('$rawLimit');
        if (check.isValid && check.minutes != null) {
          maxMinutes = check.minutes;
        }
      }

      AlarmOutputMode? outputMode;
      final rawMode = map['alarmOutputMode'];
      if (rawMode is String && rawMode.trim().isNotEmpty) {
        outputMode = AlarmOutputMode.fromStorage(rawMode.trim());
      }

      String? themeMode;
      final rawTheme = map['themeMode'];
      if (rawTheme == 'light' || rawTheme == 'dark' || rawTheme == 'system') {
        themeMode = rawTheme as String;
      }

      int? parsedActiveIdx;
      final rawActiveIdx = map['activePresetIndex'];
      if (rawActiveIdx is int) {
        parsedActiveIdx = rawActiveIdx.clamp(0, messages.length - 1);
      } else if (map['markdownMirror'] is String) {
        final mdIdx = PresetMarkdownCodec.parseActiveIndex(
          map['markdownMirror'] as String,
        );
        if (mdIdx != null) {
          parsedActiveIdx = mdIdx.clamp(0, messages.length - 1);
        }
      }

      return RousegridPortabilitySnapshot(
        presetMessages: List<String>.unmodifiable(messages),
        activePresetIndex: parsedActiveIdx,
        dailySchedule: schedule,
        maxAlertMinutes: maxMinutes,
        alarmOutputMode: outputMode,
        themeModeName: themeMode,
      );
    }

    // Fallback: allow importing a standard Markdown preset reminder file directly.
    final markdownMessages = PresetMarkdownCodec.parseMessages(trimmed);
    if (markdownMessages.isEmpty) {
      throw const FormatException(
        'Selected file is neither a valid Rousegrid JSON backup nor a non-empty Markdown reminder list.',
      );
    }
    final mdActive = PresetMarkdownCodec.parseActiveIndex(trimmed);
    return RousegridPortabilitySnapshot(
      presetMessages: List<String>.unmodifiable(markdownMessages),
      activePresetIndex: mdActive?.clamp(0, markdownMessages.length - 1),
    );
  }
}
