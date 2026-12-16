import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'alarm_output_mode.dart';

/// Diemleaf 4-button `DiemleafAlertSelector` choices mapped deterministically
/// to Rousegrid's armed state and [AlarmOutputMode].
enum DiemleafAlarmAlertChoice {
  noAlert('NO_ALERT', 'No alert'),
  notifyNoAlarm('NOTIFY_NO_ALARM', 'Notify with no alarm'),
  notifyWithAlarm('NOTIFY_WITH_ALARM', 'Notify with alarm'),
  notifyWithAlarmAndVibration(
    'NOTIFY_WITH_ALARM_AND_VIBRATION',
    'Notify with alarm & vibration',
  );

  const DiemleafAlarmAlertChoice(this.storageKey, this.label);
  final String storageKey;
  final String label;

  bool get armsAlarm => this != DiemleafAlarmAlertChoice.noAlert;

  AlarmOutputMode? get mappedOutputMode {
    switch (this) {
      case DiemleafAlarmAlertChoice.noAlert:
        return null;
      case DiemleafAlarmAlertChoice.notifyNoAlarm:
        return AlarmOutputMode.vibrationOnly;
      case DiemleafAlarmAlertChoice.notifyWithAlarm:
        return AlarmOutputMode.audibleOnly;
      case DiemleafAlarmAlertChoice.notifyWithAlarmAndVibration:
        return AlarmOutputMode.audibleAndVibration;
    }
  }

  static DiemleafAlarmAlertChoice fromAlarmState({
    required bool isEnabled,
    required AlarmOutputMode outputMode,
  }) {
    if (!isEnabled) return DiemleafAlarmAlertChoice.noAlert;
    switch (outputMode) {
      case AlarmOutputMode.vibrationOnly:
        return DiemleafAlarmAlertChoice.notifyNoAlarm;
      case AlarmOutputMode.audibleOnly:
        return DiemleafAlarmAlertChoice.notifyWithAlarm;
      case AlarmOutputMode.audibleAndVibration:
        return DiemleafAlarmAlertChoice.notifyWithAlarmAndVibration;
    }
  }
}

/// Value model and DST-safe calendar arithmetic for Rousegrid's wake-up alarm scheduler.
class DailyAlarmSchedule {
  const DailyAlarmSchedule({
    this.hour = defaultHour,
    this.minute = defaultMinute,
    this.isEnabled = false,
    this.title = defaultTitle,
    this.startDateIso,
    this.zoneId,
    this.tags = const <String>[],
  });

  static const int defaultHour = 7;
  static const int defaultMinute = 0;
  static const String defaultTitle = 'Daily Wake-Up Alarm';

  final int hour;
  final int minute;
  final bool isEnabled;
  final String title;
  final String? startDateIso;
  final String? zoneId;
  final List<String> tags;

  static bool isValidTime(int hour, int minute) =>
      hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;

  static String formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? parseIsoDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parts = raw.trim().split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime(y, m, d);
  }

  static String formatMediumDate(DateTime date) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sept',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  /// Formats a calendar date with short weekday for the Daily Wake-Up Alarm
  /// next-alarm readout (e.g., `Wed, 16 Dec 2026`).
  static String formatAlarmDateWithWeekday(DateTime date) {
    const weekdays = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    return '${weekdays[date.weekday - 1]}, ${formatMediumDate(date)}';
  }

  DailyAlarmSchedule copyWith({
    int? hour,
    int? minute,
    bool? isEnabled,
    String? title,
    String? startDateIso,
    bool clearStartDate = false,
    String? zoneId,
    bool clearZoneId = false,
    List<String>? tags,
  }) {
    return DailyAlarmSchedule(
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      isEnabled: isEnabled ?? this.isEnabled,
      title: title ?? this.title,
      startDateIso: clearStartDate ? null : (startDateIso ?? this.startDateIso),
      zoneId: clearZoneId ? null : (zoneId ?? this.zoneId),
      tags: tags ?? this.tags,
    );
  }

  /// 24-hour `HH:MM` format (e.g., `07:00`, `18:35`).
  String get formatted24h {
    final hh = hour.toString().padLeft(2, '0');
    final mm = minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  /// 12-hour `H:MM AM/PM` format (e.g., `7:00 AM`, `12:00 PM`, `12:05 AM`).
  String get formatted12h {
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    final mm = minute.toString().padLeft(2, '0');
    return '$displayHour:$mm $period';
  }

  /// Combined unambiguous readout (`07:00 (7:00 AM)`).
  String get combinedTimeLabel => '$formatted24h ($formatted12h)';

  String get effectiveTitle =>
      title.trim().isEmpty ? defaultTitle : title.trim();

  /// Computes the next strictly future occurrence after [now] using calendar-day
  /// fields so Daylight Saving Time transitions remain exact. If [startDateIso]
  /// is strictly after today, targets that calendar start date; otherwise targets
  /// today (if [hour]:[minute] is still ahead of [now]) or tomorrow.
  DateTime nextTriggerAfter(DateTime now) {
    final anchorDate = parseIsoDate(startDateIso);
    final today = DateTime(now.year, now.month, now.day);
    if (anchorDate != null) {
      final startDay = DateTime(
        anchorDate.year,
        anchorDate.month,
        anchorDate.day,
      );
      if (startDay.isAfter(today)) {
        return DateTime(
          startDay.year,
          startDay.month,
          startDay.day,
          hour,
          minute,
        );
      }
    }
    final todayCandidate = DateTime(
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (todayCandidate.isAfter(now)) {
      return todayCandidate;
    }
    return DateTime(now.year, now.month, now.day + 1, hour, minute);
  }

  /// Resolves the next strictly future alarm occurrence after [now].
  DateTime? nextOccurrenceOrNullAfter(DateTime now) => nextTriggerAfter(now);

  /// Resolves the next upcoming alarm [DateTime] for display (preferring an
  /// active [scheduledTarget] when armed, otherwise evaluating against [now]
  /// regardless of armed/disarmed state).
  DateTime resolveNextAlarmDateTime(
    DateTime now, {
    DateTime? scheduledTarget,
  }) {
    if (scheduledTarget != null) return scheduledTarget;
    return nextTriggerAfter(now);
  }

  /// Formats the next alarm date label displayed above the alarm time in
  /// `'Daily Wake-Up Alarm'`.
  String formatNextAlarmDateLabel(
    DateTime now, {
    DateTime? scheduledTarget,
  }) {
    return formatAlarmDateWithWeekday(
      resolveNextAlarmDateTime(now, scheduledTarget: scheduledTarget),
    );
  }

  /// Human-readable countdown until [nextTrigger] relative to [now].
  static String formatTimeUntil({
    required DateTime now,
    required DateTime nextTrigger,
  }) {
    final diff = nextTrigger.difference(now);
    if (diff.inSeconds <= 0) {
      return 'Ringing now…';
    }
    final totalSeconds = diff.inSeconds;
    final days = totalSeconds ~/ 86400;
    final hours = (totalSeconds % 86400) ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    if (days > 0) {
      return 'Rings in ${days}d ${hours}h';
    }
    if (hours > 0) {
      return 'Rings in ${hours}h ${minutes}m';
    }
    if (minutes > 0) {
      return 'Rings in ${minutes}m ${seconds}s';
    }
    return 'Rings in ${seconds}s';
  }

  String toStorageJson() => jsonEncode(<String, dynamic>{
    'hour': hour,
    'minute': minute,
    'isEnabled': isEnabled,
    'title': title,
    if (startDateIso != null) 'startDateIso': startDateIso,
    if (zoneId != null) 'zoneId': zoneId,
    'tags': tags,
  });

  static DailyAlarmSchedule fromStorageJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const DailyAlarmSchedule();
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final h = map['hour'];
      final m = map['minute'];
      final en = map['isEnabled'];
      if (h is int && m is int && isValidTime(h, m)) {
        return DailyAlarmSchedule(
          hour: h,
          minute: m,
          isEnabled: en is bool ? en : false,
          title: (map['title'] as String?) ?? defaultTitle,
          startDateIso: map['startDateIso'] as String?,
          zoneId: map['zoneId'] as String?,
          tags: _readStringList(map['tags']),
        );
      }
    } catch (_) {
      // Fall back to safe 07:00 disabled default on corrupted storage JSON.
    }
    return const DailyAlarmSchedule();
  }

  static List<String> _readStringList(Object? raw) {
    if (raw is! List) return const <String>[];
    final out = <String>[];
    for (final item in raw) {
      if (item is String) {
        final clean = item.trim().replaceFirst(RegExp(r'^#+'), '');
        if (clean.isNotEmpty && !out.contains(clean)) {
          out.add(clean);
        }
      }
    }
    return List<String>.unmodifiable(out);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyAlarmSchedule &&
          other.hour == hour &&
          other.minute == minute &&
          other.isEnabled == isEnabled &&
          other.title == title &&
          other.startDateIso == startDateIso &&
          other.zoneId == zoneId &&
          listEquals(other.tags, tags);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    hour,
    minute,
    isEnabled,
    title,
    startDateIso,
    zoneId,
    Object.hashAll(tags),
  ]);
}
