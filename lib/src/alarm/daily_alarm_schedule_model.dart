import 'dart:convert';

/// Value model and DST-safe calendar arithmetic for Feature 5:
/// daily scheduled wake-up alarm time (`HH:MM`) and armed state.
class DailyAlarmSchedule {
  const DailyAlarmSchedule({
    this.hour = defaultHour,
    this.minute = defaultMinute,
    this.isEnabled = false,
  });

  static const int defaultHour = 7;
  static const int defaultMinute = 0;

  final int hour;
  final int minute;
  final bool isEnabled;

  static bool isValidTime(int hour, int minute) =>
      hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59;

  DailyAlarmSchedule copyWith({
    int? hour,
    int? minute,
    bool? isEnabled,
  }) {
    return DailyAlarmSchedule(
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      isEnabled: isEnabled ?? this.isEnabled,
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

  /// Computes the next strictly future occurrence after [now] using calendar-day
  /// fields so Daylight Saving Time transitions remain exact.
  DateTime nextTriggerAfter(DateTime now) {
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
    return DateTime(
      now.year,
      now.month,
      now.day + 1,
      hour,
      minute,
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
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    if (hours > 0) {
      return 'Rings in ${hours}h ${minutes}m';
    }
    if (minutes > 0) {
      return 'Rings in ${minutes}m ${seconds}s';
    }
    return 'Rings in ${seconds}s';
  }

  String toStorageJson() => jsonEncode({
        'hour': hour,
        'minute': minute,
        'isEnabled': isEnabled,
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
        );
      }
    } catch (_) {
      // Fall back to safe 07:00 disabled default on corrupted storage JSON.
    }
    return const DailyAlarmSchedule();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyAlarmSchedule &&
          other.hour == hour &&
          other.minute == minute &&
          other.isEnabled == isEnabled;

  @override
  int get hashCode => Object.hash(hour, minute, isEnabled);
}
