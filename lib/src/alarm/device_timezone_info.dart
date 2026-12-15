/// Immutable snapshot of the device's active IANA region/time zone,
/// short zone abbreviation, UTC offset, and Daylight Saving Time status,
/// aligned with Diemleaf's `SystemClockMonitor` (`Region, Time Zone & Daylight Saving Sync`).
class DeviceTimeZoneInfo {
  const DeviceTimeZoneInfo({
    required this.zoneId,
    required this.abbreviation,
    required this.utcOffsetMinutes,
    required this.isDaylightSaving,
    this.observesDaylightSaving,
  });

  /// Canonical IANA time zone ID when available (e.g., `Australia/Melbourne`,
  /// `America/New_York`, `Asia/Tokyo`, `UTC`), or system zone name fallback.
  final String zoneId;

  /// Short zone abbreviation (e.g., `AEDT`, `AEST`, `EST`, `JST`).
  final String abbreviation;

  /// Signed offset from UTC in minutes (e.g., `+660` for `UTC+11:00`,
  /// `-300` for `UTC-05:00`, `+330` for `UTC+05:30`).
  final int utcOffsetMinutes;

  /// Whether Daylight Saving Time is currently active at the sampled instant.
  final bool isDaylightSaving;

  /// Whether this IANA region observes Daylight Saving transitions during the
  /// year (`false` for fixed-offset zones such as `UTC` or `Asia/Tokyo`).
  /// When `null`, inferred safely (`true` if [isDaylightSaving] is active,
  /// `false` for bare `UTC`/`GMT`, otherwise `true` so Standard Time notes
  /// auto-adjustment on DST change as in Diemleaf).
  final bool? observesDaylightSaving;

  bool get effectiveObservesDst {
    if (isDaylightSaving) return true;
    if (observesDaylightSaving != null) return observesDaylightSaving!;
    final upper = zoneId.trim().toUpperCase();
    if (upper == 'UTC' || upper == 'GMT' || upper == 'ETC/UTC') {
      return false;
    }
    return true;
  }

  /// Canonical `UTC±HH:MM` label (e.g., `UTC+11:00`, `UTC-05:00`, `UTC+00:00`).
  String get utcOffsetLabel => formatUtcOffsetMinutes(utcOffsetMinutes);

  /// Diemleaf-aligned DST status line (`SettingsMenuSection.TIMEZONE_DST`).
  String get dstStatusLabel {
    if (isDaylightSaving) {
      return 'Daylight Saving Time active (auto-adjusted)';
    }
    if (effectiveObservesDst) {
      return 'Standard Time active (auto-adjusts on DST change)';
    }
    return 'Standard Time (fixed UTC offset — no DST transitions)';
  }

  /// Diemleaf `SystemClockMonitor.describeZoneAt` zone description.
  String get diemleafZoneDescription {
    final cleanZone = zoneId.trim().isEmpty ? 'Local' : zoneId.trim();
    if (!effectiveObservesDst) {
      return '$cleanZone ($utcOffsetLabel)';
    }
    final dstTag = isDaylightSaving ? 'Daylight Saving Time' : 'Standard Time';
    return '$cleanZone ($utcOffsetLabel • $dstTag)';
  }

  /// Full Diemleaf `Region, Time Zone & Daylight Saving Sync` summary block.
  String get diemleafSyncSummary =>
      'Device Clock Zone: ${zoneId.trim().isEmpty ? 'Local' : zoneId.trim()} '
      '($utcOffsetLabel)\n'
      'Status: $dstStatusLabel\n'
      'Automatically synced with your phone’s system clock and IANA timezone database.';

  /// Formats [offsetMinutes] as `UTC+HH:MM` or `UTC-HH:MM`.
  static String formatUtcOffsetMinutes(int offsetMinutes) {
    final sign = offsetMinutes < 0 ? '-' : '+';
    final absMinutes = offsetMinutes.abs();
    final hh = (absMinutes ~/ 60).toString().padLeft(2, '0');
    final mm = (absMinutes % 60).toString().padLeft(2, '0');
    return 'UTC$sign$hh:$mm';
  }

  static bool _isRedundantNumericAbbreviation(String abbr, String zone) {
    final trimmed = abbr.trim();
    if (trimmed.isEmpty) return true;
    if (trimmed.toLowerCase() == zone.trim().toLowerCase()) return true;
    final upper = trimmed.toUpperCase();
    if (upper == 'UTC' || upper == 'GMT' || upper == 'Z') return true;
    if (upper.startsWith('GMT+') ||
        upper.startsWith('GMT-') ||
        upper.startsWith('UTC+') ||
        upper.startsWith('UTC-') ||
        upper.startsWith('+') ||
        upper.startsWith('-')) {
      return true;
    }
    return false;
  }

  /// Concise, unambiguous label displayed next to the alarm time in
  /// `"Daily Wake-Up Alarm"`:
  /// - `Australia/Melbourne (AEDT · UTC+11:00)` when [abbreviation] is distinct
  /// - `Australia/Melbourne (UTC+11:00)` when [abbreviation] is a numeric offset
  /// - `UTC (UTC+00:00)` when [zoneId] is `UTC`
  String get compactBadgeLabel {
    final cleanZone = zoneId.trim().isEmpty ? 'Local' : zoneId.trim();
    final offset = utcOffsetLabel;
    final upperZone = cleanZone.toUpperCase();
    if (upperZone == offset.toUpperCase()) {
      return offset;
    }
    if (!_isRedundantNumericAbbreviation(abbreviation, cleanZone)) {
      return '$cleanZone (${abbreviation.trim()} · $offset)';
    }
    return '$cleanZone ($offset)';
  }

  /// Pure-Dart fallback snapshot derived from [DateTime.now] and comparing
  /// January vs July local offsets to detect whether the local system zone
  /// observes Daylight Saving Time.
  factory DeviceTimeZoneInfo.fromSystemClock([DateTime? sample]) {
    final now = sample ?? DateTime.now();
    final rawName = now.timeZoneName.trim();
    final offsetMins = now.timeZoneOffset.inMinutes;
    final cleanName = rawName.isEmpty
        ? formatUtcOffsetMinutes(offsetMins)
        : rawName;

    final janOffset = DateTime(now.year, 1, 15, 12).timeZoneOffset.inMinutes;
    final julOffset = DateTime(now.year, 7, 15, 12).timeZoneOffset.inMinutes;
    final observesDst = janOffset != julOffset;
    final standardOffset = janOffset < julOffset ? janOffset : julOffset;
    final isDstNow = observesDst && offsetMins > standardOffset;

    return DeviceTimeZoneInfo(
      zoneId: cleanName,
      abbreviation: cleanName,
      utcOffsetMinutes: offsetMins,
      isDaylightSaving: isDstNow,
      observesDaylightSaving: observesDst,
    );
  }

  /// Parses a native platform map returned by Kotlin/Swift, falling back safely
  /// to [DeviceTimeZoneInfo.fromSystemClock] if any field is missing.
  factory DeviceTimeZoneInfo.fromNativeMap(
    Map<String, dynamic>? map, [
    DateTime? fallbackSample,
  ]) {
    final fallback = DeviceTimeZoneInfo.fromSystemClock(fallbackSample);
    if (map == null || map.isEmpty) {
      return fallback;
    }
    final rawZone = (map['zoneId'] as String?)?.trim() ?? '';
    final rawAbbr = (map['abbreviation'] as String?)?.trim() ?? '';
    final rawOffset = map['utcOffsetMinutes'];
    final rawDst = map['isDaylightSaving'];
    final rawObservesDst = map['observesDaylightSaving'];

    // Prefer Dart's system abbreviation when Android TimeZone.SHORT returns GMT+XX:XX.
    String resolvedAbbr = rawAbbr;
    if (_isRedundantNumericAbbreviation(resolvedAbbr, rawZone) &&
        !_isRedundantNumericAbbreviation(fallback.abbreviation, rawZone)) {
      resolvedAbbr = fallback.abbreviation;
    }

    return DeviceTimeZoneInfo(
      zoneId: rawZone.isNotEmpty ? rawZone : fallback.zoneId,
      abbreviation: resolvedAbbr.isNotEmpty
          ? resolvedAbbr
          : fallback.abbreviation,
      utcOffsetMinutes:
          rawOffset is num ? rawOffset.toInt() : fallback.utcOffsetMinutes,
      isDaylightSaving:
          rawDst is bool ? rawDst : fallback.isDaylightSaving,
      observesDaylightSaving: rawObservesDst is bool
          ? rawObservesDst
          : fallback.observesDaylightSaving,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceTimeZoneInfo &&
          other.zoneId == zoneId &&
          other.abbreviation == abbreviation &&
          other.utcOffsetMinutes == utcOffsetMinutes &&
          other.isDaylightSaving == isDaylightSaving &&
          other.effectiveObservesDst == effectiveObservesDst;

  @override
  int get hashCode => Object.hash(
        zoneId,
        abbreviation,
        utcOffsetMinutes,
        isDaylightSaving,
        effectiveObservesDst,
      );
}
