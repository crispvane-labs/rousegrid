/// Validation, number-pad key handling, and formatting rules for Feature 3:
/// maximum alarm sounding duration (defaulting to 30 minutes).
class AlertTimeLimitValidation {
  const AlertTimeLimitValidation._({
    required this.isValid,
    this.minutes,
    this.errorMessage,
  });

  factory AlertTimeLimitValidation.valid(int minutes) =>
      AlertTimeLimitValidation._(
        isValid: true,
        minutes: minutes,
      );

  factory AlertTimeLimitValidation.invalid(String error) =>
      AlertTimeLimitValidation._(
        isValid: false,
        errorMessage: error,
      );

  final bool isValid;
  final int? minutes;
  final String? errorMessage;
}

class AlertTimeLimitModel {
  const AlertTimeLimitModel._();

  /// Default alert time limit required by product specification (30 minutes).
  static const int defaultMinutes = 30;

  /// Minimum allowed duration in minutes.
  static const int minMinutes = 1;

  /// Maximum allowed duration in minutes (3 hours safety cap).
  static const int maxMinutes = 180;

  /// Maximum digits accepted by the in-app number pad.
  static const int maxDigits = 3;

  static const String keyClear = 'clear';
  static const String keyBackspace = 'backspace';
  static const String keyResetDefault = 'reset_default';

  /// Validates the raw digit string entered on the in-app number pad.
  static AlertTimeLimitValidation validateDigits(String rawDigits) {
    final trimmed = rawDigits.trim();
    if (trimmed.isEmpty) {
      return AlertTimeLimitValidation.invalid(
        'Enter a time limit in minutes using the number pad (default: $defaultMinutes mins).',
      );
    }
    if (!RegExp(r'^\d+$').hasMatch(trimmed)) {
      return AlertTimeLimitValidation.invalid(
        'Use digits 0–9 only for the maximum alert time limit.',
      );
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < minMinutes) {
      return AlertTimeLimitValidation.invalid(
        'Maximum alert time limit must be at least $minMinutes minute.',
      );
    }
    if (parsed > maxMinutes) {
      return AlertTimeLimitValidation.invalid(
        'Keep the maximum alert time limit between $minMinutes and $maxMinutes minutes.',
      );
    }
    return AlertTimeLimitValidation.valid(parsed);
  }

  /// Applies a single number-pad button press (`'0'`–`'9'`, [keyBackspace],
  /// [keyClear], or [keyResetDefault]) to [currentDigits].
  ///
  /// When [isAllSelected] is `true` (for example, immediately upon opening the
  /// `'Set Max Alert Time Limit'` pane where the minute value is auto-selected),
  /// typing a digit replaces the entire selection, and pressing Backspace
  /// deletes the entire selection in a single action.
  static String applyNumberPadKey({
    required String currentDigits,
    required String key,
    bool isAllSelected = false,
  }) {
    if (key == keyClear) {
      return '';
    }
    if (key == keyResetDefault) {
      return '$defaultMinutes';
    }
    if (key == keyBackspace) {
      if (currentDigits.isEmpty || isAllSelected) return '';
      return currentDigits.substring(0, currentDigits.length - 1);
    }
    if (RegExp(r'^\d$').hasMatch(key)) {
      if (isAllSelected) {
        return key;
      }
      if (currentDigits == '0') {
        // Replace leading standalone zero unless user typed 0 again.
        return key;
      }
      if (currentDigits.length >= maxDigits) {
        return currentDigits;
      }
      return '$currentDigits$key';
    }
    return currentDigits;
  }

  /// Formats remaining seconds as `MM:SS` (e.g., `30:00`, `00:59`, `120:00`).
  static String formatCountdown(int remainingSeconds) {
    final clamped = remainingSeconds < 0 ? 0 : remainingSeconds;
    final mins = clamped ~/ 60;
    final secs = clamped % 60;
    final mm = mins.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  /// Human-readable summary badge for the configured time limit.
  static String summaryLabel(int minutes) {
    final unit = minutes == 1 ? 'min' : 'mins';
    if (minutes == defaultMinutes) {
      return '$minutes $unit (Default)';
    }
    return '$minutes $unit';
  }
}
