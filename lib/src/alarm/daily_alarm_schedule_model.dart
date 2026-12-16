import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'alarm_output_mode.dart';

enum AlarmRepeatPreset {
  none('NONE', 'Does not repeat'),
  daily('DAILY', 'Repeat everyday'),
  weekly('WEEKLY', 'Repeat every week'),
  monthly('MONTHLY', 'Repeat every month'),
  yearly('YEARLY', 'Repeat every year'),
  custom('CUSTOM', 'Custom repeat');

  const AlarmRepeatPreset(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static AlarmRepeatPreset fromStorage(String? raw) {
    for (final v in values) {
      if (v.storageKey == raw) return v;
    }
    return AlarmRepeatPreset.daily;
  }
}

enum AlarmCustomUnit {
  day('DAY', 'day', 'days'),
  week('WEEK', 'week', 'weeks'),
  month('MONTH', 'month', 'months'),
  year('YEAR', 'year', 'years');

  const AlarmCustomUnit(this.storageKey, this.singular, this.plural);
  final String storageKey;
  final String singular;
  final String plural;

  static AlarmCustomUnit fromStorage(String? raw) {
    for (final v in values) {
      if (v.storageKey == raw) return v;
    }
    return AlarmCustomUnit.week;
  }
}

enum AlarmMonthlySubMode {
  eachDayNumbers('EACH_DAY_NUMBERS', 'Calendar dates'),
  onTheOrdinal('ON_THE_ORDINAL', 'Relative weekday');

  const AlarmMonthlySubMode(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static AlarmMonthlySubMode fromStorage(String? raw) {
    for (final v in values) {
      if (v.storageKey == raw) return v;
    }
    return AlarmMonthlySubMode.eachDayNumbers;
  }
}

enum AlarmOrdinalPosition {
  first('FIRST', 'first', 1),
  second('SECOND', 'second', 2),
  third('THIRD', 'third', 3),
  fourth('FOURTH', 'fourth', 4),
  fifth('FIFTH', 'fifth', 5),
  nextToLast('NEXT_TO_LAST', 'next to last', -2),
  last('LAST', 'last', -1);

  const AlarmOrdinalPosition(this.storageKey, this.label, this.setPos);
  final String storageKey;
  final String label;
  final int setPos;

  static AlarmOrdinalPosition fromStorage(String? raw) {
    for (final v in values) {
      if (v.storageKey == raw) return v;
    }
    return AlarmOrdinalPosition.first;
  }
}

enum AlarmRelativeDayUnit {
  monday('MONDAY', 'Monday', <int>[DateTime.monday]),
  tuesday('TUESDAY', 'Tuesday', <int>[DateTime.tuesday]),
  wednesday('WEDNESDAY', 'Wednesday', <int>[DateTime.wednesday]),
  thursday('THURSDAY', 'Thursday', <int>[DateTime.thursday]),
  friday('FRIDAY', 'Friday', <int>[DateTime.friday]),
  saturday('SATURDAY', 'Saturday', <int>[DateTime.saturday]),
  sunday('SUNDAY', 'Sunday', <int>[DateTime.sunday]),
  day('DAY', 'day', <int>[1, 2, 3, 4, 5, 6, 7]),
  weekday('WEEKDAY', 'weekday', <int>[1, 2, 3, 4, 5]),
  weekendDay('WEEKEND_DAY', 'weekend day', <int>[6, 7]);

  const AlarmRelativeDayUnit(this.storageKey, this.label, this.isoWeekdays);
  final String storageKey;
  final String label;
  final List<int> isoWeekdays;

  static AlarmRelativeDayUnit fromStorage(String? raw) {
    for (final v in values) {
      if (v.storageKey == raw) return v;
    }
    return AlarmRelativeDayUnit.day;
  }
}

enum AlarmRepeatEndMode {
  never('NEVER'),
  onDate('ON_DATE'),
  afterOccurrences('AFTER_OCCURRENCES');

  const AlarmRepeatEndMode(this.storageKey);
  final String storageKey;

  static AlarmRepeatEndMode fromStorage(String? raw) {
    for (final v in values) {
      if (v.storageKey == raw) return v;
    }
    return AlarmRepeatEndMode.never;
  }
}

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

/// Value model, Diemleaf `'Edit Calendar Event'` configuration, and DST-safe
/// calendar recurrence arithmetic for Rousegrid's wake-up alarm scheduler.
class DailyAlarmSchedule {
  const DailyAlarmSchedule({
    this.hour = defaultHour,
    this.minute = defaultMinute,
    this.isEnabled = false,
    this.title = defaultTitle,
    this.isPinned = false,
    this.startDateIso,
    this.endDateIso,
    this.endHour = defaultEndHour,
    this.endMinute = defaultEndMinute,
    this.zoneId,
    this.repeatPreset = AlarmRepeatPreset.daily,
    this.customInterval = 1,
    this.customUnit = AlarmCustomUnit.week,
    this.customWeekDays = const <int>[],
    this.monthlySubMode = AlarmMonthlySubMode.eachDayNumbers,
    this.customMonthDays = const <int>[],
    this.customYearMonths = const <int>[],
    this.yearlyUseOrdinal = false,
    this.ordinalPosition = AlarmOrdinalPosition.first,
    this.relativeDayUnit = AlarmRelativeDayUnit.day,
    this.endMode = AlarmRepeatEndMode.never,
    this.endUntilDateIso,
    this.endOccurrences = 5,
    this.tags = const <String>[],
  });

  static const int defaultHour = 7;
  static const int defaultMinute = 0;
  static const int defaultEndHour = 7;
  static const int defaultEndMinute = 30;
  static const String defaultTitle = 'Daily Wake-Up Alarm';
  static const int maxUserOccurrenceCount = 54750;

  final int hour;
  final int minute;
  final bool isEnabled;
  final String title;
  final bool isPinned;
  final String? startDateIso;
  final String? endDateIso;
  final int endHour;
  final int endMinute;
  final String? zoneId;
  final AlarmRepeatPreset repeatPreset;
  final int customInterval;
  final AlarmCustomUnit customUnit;
  final List<int> customWeekDays;
  final AlarmMonthlySubMode monthlySubMode;
  final List<int> customMonthDays;
  final List<int> customYearMonths;
  final bool yearlyUseOrdinal;
  final AlarmOrdinalPosition ordinalPosition;
  final AlarmRelativeDayUnit relativeDayUnit;
  final AlarmRepeatEndMode endMode;
  final String? endUntilDateIso;
  final int endOccurrences;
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
    bool? isPinned,
    String? startDateIso,
    bool clearStartDate = false,
    String? endDateIso,
    bool clearEndDate = false,
    int? endHour,
    int? endMinute,
    String? zoneId,
    bool clearZoneId = false,
    AlarmRepeatPreset? repeatPreset,
    int? customInterval,
    AlarmCustomUnit? customUnit,
    List<int>? customWeekDays,
    AlarmMonthlySubMode? monthlySubMode,
    List<int>? customMonthDays,
    List<int>? customYearMonths,
    bool? yearlyUseOrdinal,
    AlarmOrdinalPosition? ordinalPosition,
    AlarmRelativeDayUnit? relativeDayUnit,
    AlarmRepeatEndMode? endMode,
    String? endUntilDateIso,
    bool clearEndUntilDate = false,
    int? endOccurrences,
    List<String>? tags,
  }) {
    return DailyAlarmSchedule(
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      isEnabled: isEnabled ?? this.isEnabled,
      title: title ?? this.title,
      isPinned: isPinned ?? this.isPinned,
      startDateIso: clearStartDate ? null : (startDateIso ?? this.startDateIso),
      endDateIso: clearEndDate ? null : (endDateIso ?? this.endDateIso),
      endHour: endHour ?? this.endHour,
      endMinute: endMinute ?? this.endMinute,
      zoneId: clearZoneId ? null : (zoneId ?? this.zoneId),
      repeatPreset: repeatPreset ?? this.repeatPreset,
      customInterval: customInterval ?? this.customInterval,
      customUnit: customUnit ?? this.customUnit,
      customWeekDays: customWeekDays ?? this.customWeekDays,
      monthlySubMode: monthlySubMode ?? this.monthlySubMode,
      customMonthDays: customMonthDays ?? this.customMonthDays,
      customYearMonths: customYearMonths ?? this.customYearMonths,
      yearlyUseOrdinal: yearlyUseOrdinal ?? this.yearlyUseOrdinal,
      ordinalPosition: ordinalPosition ?? this.ordinalPosition,
      relativeDayUnit: relativeDayUnit ?? this.relativeDayUnit,
      endMode: endMode ?? this.endMode,
      endUntilDateIso: clearEndUntilDate
          ? null
          : (endUntilDateIso ?? this.endUntilDateIso),
      endOccurrences: endOccurrences ?? this.endOccurrences,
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

  String get repeatSummaryLabel {
    final startD = parseIsoDate(startDateIso);
    switch (repeatPreset) {
      case AlarmRepeatPreset.none:
        if (startD != null) {
          return 'Does not repeat (${formatMediumDate(startD)})';
        }
        return 'Does not repeat';
      case AlarmRepeatPreset.daily:
        return _appendEndSuffix('Repeat everyday');
      case AlarmRepeatPreset.weekly:
        return _appendEndSuffix('Repeat every week');
      case AlarmRepeatPreset.monthly:
        return _appendEndSuffix('Repeat every month');
      case AlarmRepeatPreset.yearly:
        return _appendEndSuffix('Repeat every year');
      case AlarmRepeatPreset.custom:
        final n = customInterval < 1 ? 1 : customInterval;
        final unitWord = n == 1 ? customUnit.singular : customUnit.plural;
        var base = n == 1 ? 'Every $unitWord' : 'Every $n $unitWord';
        if (customUnit == AlarmCustomUnit.week && customWeekDays.isNotEmpty) {
          const names = <int, String>{
            DateTime.monday: 'Mon',
            DateTime.tuesday: 'Tue',
            DateTime.wednesday: 'Wed',
            DateTime.thursday: 'Thu',
            DateTime.friday: 'Fri',
            DateTime.saturday: 'Sat',
            DateTime.sunday: 'Sun',
          };
          final sorted = List<int>.from(customWeekDays)..sort();
          final labels = sorted
              .where(names.containsKey)
              .map((d) => names[d]!)
              .join(', ');
          if (labels.isNotEmpty) {
            base = '$base ($labels)';
          }
        }
        return _appendEndSuffix(base);
    }
  }

  String _appendEndSuffix(String base) {
    switch (endMode) {
      case AlarmRepeatEndMode.never:
        return base;
      case AlarmRepeatEndMode.onDate:
        final until = parseIsoDate(endUntilDateIso);
        if (until != null) {
          return '$base · until ${formatMediumDate(until)}';
        }
        return base;
      case AlarmRepeatEndMode.afterOccurrences:
        final count = endOccurrences < 1 ? 1 : endOccurrences;
        return '$base · $count ${count == 1 ? 'occurrence' : 'occurrences'}';
    }
  }

  /// Resolves the next strictly future alarm occurrence after [now], or `null`
  /// if a non-repeating (`Does not repeat`) or bounded (`Ends -> On / After`)
  /// calendar schedule has no remaining future occurrences.
  DateTime? nextOccurrenceOrNullAfter(DateTime now) {
    final anchorDate =
        parseIsoDate(startDateIso) ?? DateTime(now.year, now.month, now.day);
    final untilDate = endMode == AlarmRepeatEndMode.onDate
        ? parseIsoDate(endUntilDateIso)
        : null;
    final maxCount = endMode == AlarmRepeatEndMode.afterOccurrences
        ? endOccurrences.clamp(1, maxUserOccurrenceCount)
        : null;

    if (repeatPreset == AlarmRepeatPreset.none) {
      if (startDateIso == null) {
        final todayCandidate = DateTime(
          now.year,
          now.month,
          now.day,
          hour,
          minute,
        );
        return todayCandidate.isAfter(now)
            ? todayCandidate
            : DateTime(now.year, now.month, now.day + 1, hour, minute);
      }
      final singleCandidate = DateTime(
        anchorDate.year,
        anchorDate.month,
        anchorDate.day,
        hour,
        minute,
      );
      return singleCandidate.isAfter(now) ? singleCandidate : null;
    }

    // Fast path for unbounded daily repeat starting on or before today.
    if (repeatPreset == AlarmRepeatPreset.daily &&
        endMode == AlarmRepeatEndMode.never) {
      final startDay = DateTime(
        anchorDate.year,
        anchorDate.month,
        anchorDate.day,
      );
      final today = DateTime(now.year, now.month, now.day);
      if (!startDay.isAfter(today)) {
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
    }

    // Bounded forward calendar walk from anchorDate (up to ~6 years / 2,200 days)
    // so count-limited (`After Z occurrences`) and custom patterns stay exact across DST.
    final startSearchDay =
        (maxCount == null &&
            repeatPreset == AlarmRepeatPreset.daily &&
            anchorDate.isBefore(DateTime(now.year, now.month, now.day)))
        ? DateTime(now.year, now.month, now.day)
        : DateTime(anchorDate.year, anchorDate.month, anchorDate.day);

    int matchedOccurrences = 0;
    const int maxScanDays = 2500;
    for (int offset = 0; offset <= maxScanDays; offset++) {
      final candidateDay = DateTime(
        startSearchDay.year,
        startSearchDay.month,
        startSearchDay.day + offset,
      );
      if (untilDate != null &&
          candidateDay.isAfter(
            DateTime(untilDate.year, untilDate.month, untilDate.day),
          )) {
        return null;
      }
      if (!_matchesRecurrenceDay(candidateDay, anchorDate)) {
        continue;
      }
      matchedOccurrences++;
      if (maxCount != null && matchedOccurrences > maxCount) {
        return null;
      }
      final candidateDateTime = DateTime(
        candidateDay.year,
        candidateDay.month,
        candidateDay.day,
        hour,
        minute,
      );
      if (candidateDateTime.isAfter(now)) {
        return candidateDateTime;
      }
    }
    return null;
  }

  bool _matchesRecurrenceDay(DateTime day, DateTime anchor) {
    if (day.isBefore(DateTime(anchor.year, anchor.month, anchor.day))) {
      return false;
    }
    final interval = customInterval < 1 ? 1 : customInterval;
    switch (repeatPreset) {
      case AlarmRepeatPreset.none:
        return day.year == anchor.year &&
            day.month == anchor.month &&
            day.day == anchor.day;
      case AlarmRepeatPreset.daily:
        return true;
      case AlarmRepeatPreset.weekly:
        return day.weekday == anchor.weekday;
      case AlarmRepeatPreset.monthly:
        return day.day == anchor.day;
      case AlarmRepeatPreset.yearly:
        return day.month == anchor.month && day.day == anchor.day;
      case AlarmRepeatPreset.custom:
        switch (customUnit) {
          case AlarmCustomUnit.day:
            final diffDays = _calendarDayDiff(anchor, day);
            return diffDays >= 0 && diffDays % interval == 0;
          case AlarmCustomUnit.week:
            final anchorWeekStart = DateTime(
              anchor.year,
              anchor.month,
              anchor.day - (anchor.weekday % 7),
            );
            final dayWeekStart = DateTime(
              day.year,
              day.month,
              day.day - (day.weekday % 7),
            );
            final diffWeeks = _calendarDayDiff(anchorWeekStart, dayWeekStart) ~/
                7;
            if (diffWeeks < 0 || diffWeeks % interval != 0) return false;
            final activeDays = customWeekDays.isEmpty
                ? <int>[anchor.weekday]
                : customWeekDays;
            return activeDays.contains(day.weekday);
          case AlarmCustomUnit.month:
            final diffMonths =
                (day.year - anchor.year) * 12 + (day.month - anchor.month);
            if (diffMonths < 0 || diffMonths % interval != 0) return false;
            if (monthlySubMode == AlarmMonthlySubMode.eachDayNumbers) {
              final activeMonthDays = customMonthDays.isEmpty
                  ? <int>[anchor.day]
                  : customMonthDays;
              return activeMonthDays.contains(day.day);
            }
            return _matchesMonthlyOrdinal(day);
          case AlarmCustomUnit.year:
            final diffYears = day.year - anchor.year;
            if (diffYears < 0 || diffYears % interval != 0) return false;
            final activeMonths = customYearMonths.isEmpty
                ? <int>[anchor.month]
                : customYearMonths;
            if (!activeMonths.contains(day.month)) return false;
            if (yearlyUseOrdinal) {
              return _matchesMonthlyOrdinal(day);
            }
            final maxDayInMonth = DateTime(day.year, day.month + 1, 0).day;
            final targetDay = anchor.day > maxDayInMonth
                ? maxDayInMonth
                : anchor.day;
            return day.day == targetDay;
        }
    }
  }

  static int _calendarDayDiff(DateTime a, DateTime b) {
    final utcA = DateTime.utc(a.year, a.month, a.day);
    final utcB = DateTime.utc(b.year, b.month, b.day);
    return utcB.difference(utcA).inDays;
  }

  bool _matchesMonthlyOrdinal(DateTime day) {
    final daysInMonth = DateTime(day.year, day.month + 1, 0).day;
    final matchingDays = <int>[];
    for (int d = 1; d <= daysInMonth; d++) {
      final dt = DateTime(day.year, day.month, d);
      if (relativeDayUnit.isoWeekdays.contains(dt.weekday)) {
        matchingDays.add(d);
      }
    }
    if (matchingDays.isEmpty) return false;
    final pos = ordinalPosition.setPos;
    int? chosenDay;
    if (pos > 0) {
      if (pos <= matchingDays.length) {
        chosenDay = matchingDays[pos - 1];
      }
    } else {
      final idx = matchingDays.length + pos;
      if (idx >= 0 && idx < matchingDays.length) {
        chosenDay = matchingDays[idx];
      }
    }
    return chosenDay == day.day;
  }

  /// Resolves the next upcoming alarm [DateTime] for display (preferring an
  /// active [scheduledTarget] when armed, otherwise evaluating the recurrence
  /// schedule against [now] regardless of armed/disarmed toggle state).
  DateTime? resolveNextAlarmDateTime(
    DateTime now, {
    DateTime? scheduledTarget,
  }) {
    if (scheduledTarget != null) return scheduledTarget;
    return nextOccurrenceOrNullAfter(now);
  }

  /// Formats the next alarm date label displayed above the alarm time in
  /// `'Daily Wake-Up Alarm'`. If a bounded or non-repeating schedule has
  /// already completed all occurrences, appends `(Completed)` to its anchor date.
  String formatNextAlarmDateLabel(
    DateTime now, {
    DateTime? scheduledTarget,
  }) {
    final next = resolveNextAlarmDateTime(
      now,
      scheduledTarget: scheduledTarget,
    );
    if (next != null) {
      return formatAlarmDateWithWeekday(next);
    }
    final anchor = parseIsoDate(startDateIso);
    if (anchor != null) {
      return '${formatAlarmDateWithWeekday(anchor)} (Completed)';
    }
    return formatAlarmDateWithWeekday(nextTriggerAfter(now));
  }

  /// Computes the next strictly future occurrence after [now] using calendar-day
  /// fields so Daylight Saving Time transitions remain exact. Falls back to the
  /// next daily wall-clock occurrence if a bounded pattern has expired.
  DateTime nextTriggerAfter(DateTime now) {
    final resolved = nextOccurrenceOrNullAfter(now);
    if (resolved != null) return resolved;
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
    'isPinned': isPinned,
    if (startDateIso != null) 'startDateIso': startDateIso,
    if (endDateIso != null) 'endDateIso': endDateIso,
    'endHour': endHour,
    'endMinute': endMinute,
    if (zoneId != null) 'zoneId': zoneId,
    'repeatPreset': repeatPreset.storageKey,
    'customInterval': customInterval,
    'customUnit': customUnit.storageKey,
    'customWeekDays': customWeekDays,
    'monthlySubMode': monthlySubMode.storageKey,
    'customMonthDays': customMonthDays,
    'customYearMonths': customYearMonths,
    'yearlyUseOrdinal': yearlyUseOrdinal,
    'ordinalPosition': ordinalPosition.storageKey,
    'relativeDayUnit': relativeDayUnit.storageKey,
    'endMode': endMode.storageKey,
    if (endUntilDateIso != null) 'endUntilDateIso': endUntilDateIso,
    'endOccurrences': endOccurrences,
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
        final rawEndH = map['endHour'];
        final rawEndM = map['endMinute'];
        final validEnd =
            rawEndH is int && rawEndM is int && isValidTime(rawEndH, rawEndM);
        return DailyAlarmSchedule(
          hour: h,
          minute: m,
          isEnabled: en is bool ? en : false,
          title: (map['title'] as String?) ?? defaultTitle,
          isPinned: (map['isPinned'] as bool?) ?? false,
          startDateIso: map['startDateIso'] as String?,
          endDateIso: map['endDateIso'] as String?,
          endHour: validEnd ? rawEndH : defaultEndHour,
          endMinute: validEnd ? rawEndM : defaultEndMinute,
          zoneId: map['zoneId'] as String?,
          repeatPreset: AlarmRepeatPreset.fromStorage(
            map['repeatPreset'] as String?,
          ),
          customInterval: ((map['customInterval'] as num?)?.toInt() ?? 1).clamp(
            1,
            999,
          ),
          customUnit: AlarmCustomUnit.fromStorage(map['customUnit'] as String?),
          customWeekDays: _readIntList(map['customWeekDays'], 1, 7),
          monthlySubMode: AlarmMonthlySubMode.fromStorage(
            map['monthlySubMode'] as String?,
          ),
          customMonthDays: _readIntList(map['customMonthDays'], 1, 31),
          customYearMonths: _readIntList(map['customYearMonths'], 1, 12),
          yearlyUseOrdinal: (map['yearlyUseOrdinal'] as bool?) ?? false,
          ordinalPosition: AlarmOrdinalPosition.fromStorage(
            map['ordinalPosition'] as String?,
          ),
          relativeDayUnit: AlarmRelativeDayUnit.fromStorage(
            map['relativeDayUnit'] as String?,
          ),
          endMode: AlarmRepeatEndMode.fromStorage(map['endMode'] as String?),
          endUntilDateIso: map['endUntilDateIso'] as String?,
          endOccurrences: ((map['endOccurrences'] as num?)?.toInt() ?? 5).clamp(
            1,
            maxUserOccurrenceCount,
          ),
          tags: _readStringList(map['tags']),
        );
      }
    } catch (_) {
      // Fall back to safe 07:00 disabled default on corrupted storage JSON.
    }
    return const DailyAlarmSchedule();
  }

  static List<int> _readIntList(Object? raw, int min, int max) {
    if (raw is! List) return const <int>[];
    final out = <int>[];
    for (final item in raw) {
      if (item is num) {
        final v = item.toInt();
        if (v >= min && v <= max && !out.contains(v)) {
          out.add(v);
        }
      }
    }
    return List<int>.unmodifiable(out);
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
          other.isPinned == isPinned &&
          other.startDateIso == startDateIso &&
          other.endDateIso == endDateIso &&
          other.endHour == endHour &&
          other.endMinute == endMinute &&
          other.zoneId == zoneId &&
          other.repeatPreset == repeatPreset &&
          other.customInterval == customInterval &&
          other.customUnit == customUnit &&
          listEquals(other.customWeekDays, customWeekDays) &&
          other.monthlySubMode == monthlySubMode &&
          listEquals(other.customMonthDays, customMonthDays) &&
          listEquals(other.customYearMonths, customYearMonths) &&
          other.yearlyUseOrdinal == yearlyUseOrdinal &&
          other.ordinalPosition == ordinalPosition &&
          other.relativeDayUnit == relativeDayUnit &&
          other.endMode == endMode &&
          other.endUntilDateIso == endUntilDateIso &&
          other.endOccurrences == endOccurrences &&
          listEquals(other.tags, tags);

  @override
  int get hashCode => Object.hashAll(<Object?>[
    hour,
    minute,
    isEnabled,
    title,
    isPinned,
    startDateIso,
    endDateIso,
    endHour,
    endMinute,
    zoneId,
    repeatPreset,
    customInterval,
    customUnit,
    Object.hashAll(customWeekDays),
    monthlySubMode,
    Object.hashAll(customMonthDays),
    Object.hashAll(customYearMonths),
    yearlyUseOrdinal,
    ordinalPosition,
    relativeDayUnit,
    endMode,
    endUntilDateIso,
    endOccurrences,
    Object.hashAll(tags),
  ]);
}
