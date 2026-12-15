/// Diemleaf-compatible plain-text natural-language parsers for:
/// 1. [EnglishNumberWordNormalizer]: digits or English words (`0..99999`,
///    ordinals `first..twelfth`, and spoken years like `twenty twenty seven`).
/// 2. [PlainEnglishDurationParser]: plain-English word-only duration strings
///    (`"one hour"`, `"forty five minutes"`, `"fourty five minutes"`,
///    `"half an hour"`, `"one and a half hours"`) rejecting digits.
/// 3. [MonthYearJumpParser]: `Jump to Month` & `Jump to Year` (`Time Travel`)
///    plain-text expressions (`"March"`, `"three"`, `"3"`, `"next month"`,
///    `"2027"`, `"twenty twenty seven"`, `"next year"`).
class EnglishNumberWordNormalizer {
  const EnglishNumberWordNormalizer._();

  static const Map<String, int> _ones = <String, int>{
    'zero': 0,
    'oh': 0,
    'o': 0,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
  };

  static const Map<String, int> _teens = <String, int>{
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'thirteen': 13,
    'fourteen': 14,
    'fifteen': 15,
    'sixteen': 16,
    'seventeen': 17,
    'eighteen': 18,
    'nineteen': 19,
  };

  static const Map<String, int> _tens = <String, int>{
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
    'fourty': 40,
    'fifty': 50,
    'sixty': 60,
    'seventy': 70,
    'eighty': 80,
    'ninety': 90,
  };

  static const Map<String, int> _ordinals1To12 = <String, int>{
    'first': 1,
    '1st': 1,
    'second': 2,
    '2nd': 2,
    'third': 3,
    '3rd': 3,
    'fourth': 4,
    '4th': 4,
    'fifth': 5,
    '5th': 5,
    'sixth': 6,
    '6th': 6,
    'seventh': 7,
    '7th': 7,
    'eighth': 8,
    '8th': 8,
    'ninth': 9,
    '9th': 9,
    'tenth': 10,
    '10th': 10,
    'eleventh': 11,
    '11th': 11,
    'twelfth': 12,
    'twelveth': 12,
    '12th': 12,
  };

  static const String _tensWords =
      'twenty|thirty|forty|fourty|fifty|sixty|seventy|eighty|ninety';
  static const String _ones1To9 =
      'one|two|three|four|five|six|seven|eight|nine';
  static const String _teensWords =
      'ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen';
  static const String _num1To99 =
      '(?:(?:$_tensWords)(?:[\\s-]+(?:$_ones1To9))?|(?:$_teensWords)|(?:$_ones1To9))';
  static const String _num1To999 =
      '(?:(?:$_ones1To9)\\s+hundred(?:\\s+and)?(?:\\s+$_num1To99)?|$_num1To99)';
  static const String _num1To99999 =
      '(?:$_num1To99\\s+thousand(?:\\s+and)?(?:\\s+$_num1To999)?|$_num1To999)';

  static final RegExp _halfAnHourRegex = RegExp(
    r'\bhalf\s+an\s+hour\b',
    caseSensitive: false,
  );
  static final RegExp _oneAndAHalfHoursRegex = RegExp(
    '\\b($_num1To99)\\s+and\\s+a\\s+half\\s+(hours?|hrs?)\\b',
    caseSensitive: false,
  );
  static final RegExp _articleUnitRegex = RegExp(
    r'\b(?:an?)\s+(minute|min|hour|hr|day|week|wk|month|year|occurrence|occurence|time)\b',
    caseSensitive: false,
  );
  static final RegExp _numberBeforeUnitRegex = RegExp(
    '\\b($_num1To99999)\\s+(minutes?|mins?|m|hours?|hrs?|h|days?|d|weeks?|wks?|w|months?|years?|occurrences?|occurences?|times?)\\b',
    caseSensitive: false,
  );

  static String normalize(String input) {
    var text = input;
    text = text.replaceAll(_halfAnHourRegex, '30 minutes');
    text = text.replaceAllMapped(_oneAndAHalfHoursRegex, (match) {
      final base = parseNumberOrWords(match.group(1) ?? '');
      if (base == null) return match.group(0)!;
      return '$base.5 hours';
    });
    text = text.replaceAllMapped(_articleUnitRegex, (match) {
      return '1 ${match.group(1)}';
    });
    text = text.replaceAllMapped(_numberBeforeUnitRegex, (match) {
      final numVal = parseNumberOrWords(match.group(1) ?? '');
      if (numVal == null) return match.group(0)!;
      final rawUnit = match.group(2) ?? '';
      final normalizedUnit = rawUnit.toLowerCase().startsWith('occurence')
          ? 'occurrences'
          : rawUnit;
      return '$numVal $normalizedUnit';
    });
    return text;
  }

  /// Parses digits OR English number words (`0..99999`, ordinals `1st..12th`,
  /// and spoken years like `"twenty twenty seven"` -> `2027`).
  static int? parseNumberOrWords(String raw) {
    final cleaned = raw.toLowerCase().trim().replaceAll(',', '');
    if (cleaned.isEmpty) return null;

    final directInt = int.tryParse(cleaned);
    if (directInt != null) return directInt;

    final ordinal = _ordinals1To12[cleaned];
    if (ordinal != null) return ordinal;

    final tokens = cleaned
        .split(RegExp(r'[\s-]+'))
        .where((t) => t.isNotEmpty && t != 'and')
        .toList();
    if (tokens.isEmpty) return null;

    if (tokens.length == 1) {
      final t = tokens.first;
      return _ones[t] ?? _teens[t] ?? _tens[t] ?? _ordinals1To12[t];
    }

    final standard = _parseStandardCardinalTokens(tokens);
    if (standard != null) return standard;

    final century = _teens[tokens.first] ?? _tens[tokens.first];
    if (century != null && century >= 19 && century <= 21) {
      final tail = _parseTwoPartSubHundred(tokens.sublist(1));
      if (tail != null && tail >= 0 && tail <= 99) {
        return century * 100 + tail;
      }
    }
    return null;
  }

  static int? _parseStandardCardinalTokens(List<String> tokens) {
    int total = 0;
    int current = 0;
    for (final token in tokens) {
      if (_ones.containsKey(token)) {
        if (current % 10 != 0) return null;
        current += _ones[token]!;
      } else if (_teens.containsKey(token)) {
        if (current % 100 != 0) return null;
        current += _teens[token]!;
      } else if (_tens.containsKey(token)) {
        if (current % 100 != 0) return null;
        current += _tens[token]!;
      } else if (token == 'hundred') {
        if (current == 0) current = 1;
        current *= 100;
      } else if (token == 'thousand') {
        if (current == 0) current = 1;
        total += current * 1000;
        current = 0;
      } else {
        return null;
      }
    }
    return total + current;
  }

  static int? _parseTwoPartSubHundred(List<String> tokens) {
    if (tokens.length == 1) {
      final t = tokens.first;
      return _ones[t] ?? _teens[t] ?? _tens[t];
    }
    if (tokens.length == 2) {
      final first = tokens[0];
      final second = tokens[1];
      if ((first == 'oh' || first == 'o' || first == 'zero') &&
          _ones.containsKey(second)) {
        return _ones[second];
      }
      if (_tens.containsKey(first) && _ones.containsKey(second)) {
        return _tens[first]! + _ones[second]!;
      }
    }
    return null;
  }
}

class PlainEnglishDurationParser {
  const PlainEnglishDurationParser._();

  static final RegExp _digitRegex = RegExp(r'\d');
  static final RegExp _nonWordFilter = RegExp(r"[^A-Za-z\s\-']");
  static final RegExp _normalizedChunkRegex = RegExp(
    r'(\d+(?:\.\d+)?)\s*(minutes?|mins?|m|hours?|hrs?|h|days?|d|weeks?|wks?|w)\b',
    caseSensitive: false,
  );

  /// Strips non-letter/space/hyphen/apostrophe characters so the Diemleaf
  /// duration textbox accepts plain English words only.
  static String filterPlainEnglishInput(String raw) =>
      raw.replaceAll(_nonWordFilter, '');

  /// Parses plain-English word duration into total positive minutes, or `null`.
  static int? parseMinutes(String plainEnglishText) {
    final trimmed = plainEnglishText.trim();
    if (trimmed.isEmpty) return null;
    if (_digitRegex.hasMatch(trimmed)) return null;

    final normalized = EnglishNumberWordNormalizer.normalize(trimmed);
    final matches = _normalizedChunkRegex.allMatches(normalized).toList();
    if (matches.isEmpty) return null;

    int totalMinutes = 0;
    for (final m in matches) {
      final amount = double.tryParse(m.group(1) ?? '');
      if (amount == null) continue;
      final unit = (m.group(2) ?? '').toLowerCase();
      if (unit.startsWith('w')) {
        totalMinutes += (amount * 7 * 1440).round();
      } else if (unit.startsWith('d')) {
        totalMinutes += (amount * 1440).round();
      } else if (unit.startsWith('h')) {
        totalMinutes += (amount * 60).round();
      } else {
        totalMinutes += amount.round();
      }
    }
    return totalMinutes > 0 ? totalMinutes : null;
  }
}

class YearMonthValue {
  const YearMonthValue(this.year, this.month);

  final int year;
  final int month;

  YearMonthValue plusMonths(int delta) {
    final zeroBased = (year * 12 + (month - 1)) + delta;
    final nextYear = (zeroBased / 12).floor();
    final nextMonth = (zeroBased % 12) + 1;
    return YearMonthValue(
      nextYear.clamp(
        MonthYearJumpParser.minSupportedYear,
        MonthYearJumpParser.maxSupportedYear,
      ),
      nextMonth,
    );
  }

  int get daysInMonth => DateTime(year, month + 1, 0).day;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is YearMonthValue && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

class MonthYearJumpParser {
  const MonthYearJumpParser._();

  static const int minSupportedYear = 1970;
  static const int maxSupportedYear = 2200;

  static const List<String> fullMonthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const Map<String, int> _monthAliases = <String, int>{
    'january': 1,
    'jan': 1,
    'february': 2,
    'feb': 2,
    'march': 3,
    'mar': 3,
    'april': 4,
    'apr': 4,
    'may': 5,
    'june': 6,
    'jun': 6,
    'july': 7,
    'jul': 7,
    'august': 8,
    'aug': 8,
    'september': 9,
    'sept': 9,
    'sep': 9,
    'october': 10,
    'oct': 10,
    'november': 11,
    'nov': 11,
    'december': 12,
    'dec': 12,
  };

  static YearMonthValue? parseMonthJump({
    required String rawInput,
    required YearMonthValue currentDisplayed,
    YearMonthValue? todayMonth,
  }) {
    final now = DateTime.now();
    final effectiveToday = todayMonth ?? YearMonthValue(now.year, now.month);
    final fullLower = rawInput.trim().toLowerCase();
    if (fullLower.isEmpty) return null;

    if (fullLower == 'this month' ||
        fullLower == 'current month' ||
        fullLower == 'now' ||
        fullLower == 'today') {
      return effectiveToday;
    }
    if (fullLower == 'next month') {
      return currentDisplayed.plusMonths(1);
    }
    if (fullLower == 'last month' ||
        fullLower == 'previous month' ||
        fullLower == 'prev month') {
      return currentDisplayed.plusMonths(-1);
    }

    final normalized = EnglishNumberWordNormalizer.normalize(fullLower);
    final inMonths = RegExp(r'\bin\s+(\d{1,2})\s+months?\b').firstMatch(
      normalized,
    );
    if (inMonths != null) {
      final delta = int.tryParse(inMonths.group(1) ?? '');
      if (delta != null) return currentDisplayed.plusMonths(delta);
    }
    final agoMonths = RegExp(r'\b(\d{1,2})\s+months?\s+ago\b').firstMatch(
      normalized,
    );
    if (agoMonths != null) {
      final delta = int.tryParse(agoMonths.group(1) ?? '');
      if (delta != null) return currentDisplayed.plusMonths(-delta);
    }

    var cleaned = fullLower;
    for (final prefix in const <String>['jump to ', 'go to ', 'month ']) {
      if (cleaned.startsWith(prefix)) {
        cleaned = cleaned.substring(prefix.length).trim();
      }
    }
    if (cleaned.endsWith(' month')) {
      cleaned = cleaned.substring(0, cleaned.length - 6).trim();
    }
    if (cleaned.isEmpty) return null;

    final tokens = cleaned
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isNotEmpty) {
      final firstToken = tokens.first.replaceAll(RegExp(r'[.,]+$'), '');
      final matchedMonth = _monthAliases[firstToken];
      if (matchedMonth != null) {
        int? trailingYear;
        if (tokens.length > 1) {
          trailingYear = parseYearJump(
            rawInput: tokens.sublist(1).join(' '),
            currentDisplayedYear: currentDisplayed.year,
            todayYear: effectiveToday.year,
          );
        }
        return YearMonthValue(
          trailingYear ?? currentDisplayed.year,
          matchedMonth,
        );
      }
    }

    final monthNumber = EnglishNumberWordNormalizer.parseNumberOrWords(cleaned);
    if (monthNumber != null && monthNumber >= 1 && monthNumber <= 12) {
      return YearMonthValue(currentDisplayed.year, monthNumber);
    }
    return null;
  }

  static int? parseYearJump({
    required String rawInput,
    required int currentDisplayedYear,
    int? todayYear,
  }) {
    final effectiveTodayYear = todayYear ?? DateTime.now().year;
    var fullLower = rawInput.trim().toLowerCase();
    for (final prefix in const <String>['jump to ', 'go to ', 'year ']) {
      if (fullLower.startsWith(prefix)) {
        fullLower = fullLower.substring(prefix.length).trim();
      }
    }
    if (fullLower.isEmpty) return null;

    if (fullLower == 'this year' ||
        fullLower == 'current year' ||
        fullLower == 'now' ||
        fullLower == 'today') {
      return effectiveTodayYear.clamp(minSupportedYear, maxSupportedYear);
    }
    if (fullLower == 'next year') {
      final next = currentDisplayedYear + 1;
      return (next >= minSupportedYear && next <= maxSupportedYear)
          ? next
          : null;
    }
    if (fullLower == 'last year' ||
        fullLower == 'previous year' ||
        fullLower == 'prev year') {
      final prev = currentDisplayedYear - 1;
      return (prev >= minSupportedYear && prev <= maxSupportedYear)
          ? prev
          : null;
    }

    final normalized = EnglishNumberWordNormalizer.normalize(fullLower);
    final inYears = RegExp(r'\bin\s+(\d{1,2})\s+years?\b').firstMatch(
      normalized,
    );
    if (inYears != null) {
      final delta = int.tryParse(inYears.group(1) ?? '');
      if (delta != null) {
        final target = currentDisplayedYear + delta;
        return (target >= minSupportedYear && target <= maxSupportedYear)
            ? target
            : null;
      }
    }
    final agoYears = RegExp(r'\b(\d{1,2})\s+years?\s+ago\b').firstMatch(
      normalized,
    );
    if (agoYears != null) {
      final delta = int.tryParse(agoYears.group(1) ?? '');
      if (delta != null) {
        final target = currentDisplayedYear - delta;
        return (target >= minSupportedYear && target <= maxSupportedYear)
            ? target
            : null;
      }
    }

    final parsed = EnglishNumberWordNormalizer.parseNumberOrWords(fullLower);
    if (parsed != null &&
        parsed >= minSupportedYear &&
        parsed <= maxSupportedYear) {
      return parsed;
    }
    return null;
  }
}
