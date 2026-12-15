/// Deterministic, zero-network multilingual language and native-accent detector
/// for Rousegrid preset wake-up reminder messages.
class DetectedLanguage {
  const DetectedLanguage({
    required this.bcp47Tag,
    required this.englishName,
    required this.nativeName,
    required this.femaleVoiceProfile,
    this.isRtl = false,
  });

  /// Canonical BCP-47 locale tag passed to neural and on-device female TTS engines.
  final String bcp47Tag;

  /// Human-readable English display name.
  final String englishName;

  /// Native script display name.
  final String nativeName;

  /// Summary of the native female speaker accent/prosody selected for this language.
  final String femaleVoiceProfile;

  /// Whether text layout should render right-to-left.
  final bool isRtl;

  String get badgeLabel => '$englishName ($nativeName · $bcp47Tag)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DetectedLanguage &&
          other.bcp47Tag == bcp47Tag &&
          other.englishName == englishName &&
          other.nativeName == nativeName &&
          other.femaleVoiceProfile == femaleVoiceProfile &&
          other.isRtl == isRtl;

  @override
  int get hashCode => Object.hash(
        bcp47Tag,
        englishName,
        nativeName,
        femaleVoiceProfile,
        isRtl,
      );
}

class LanguageDetector {
  const LanguageDetector._();

  static const DetectedLanguage english = DetectedLanguage(
    bcp47Tag: 'en-AU',
    englishName: 'English',
    nativeName: 'English',
    femaleVoiceProfile: 'Lifelike Native English Female Voice',
  );

  static const DetectedLanguage mandarinSimplified = DetectedLanguage(
    bcp47Tag: 'zh-CN',
    englishName: 'Mandarin Chinese',
    nativeName: '简体中文',
    femaleVoiceProfile: 'Native Mandarin Female Voice (Standard Putonghua)',
  );

  static const DetectedLanguage mandarinTraditional = DetectedLanguage(
    bcp47Tag: 'zh-TW',
    englishName: 'Mandarin Chinese (Traditional)',
    nativeName: '繁體中文',
    femaleVoiceProfile: 'Native Mandarin Female Voice (Traditional Locale)',
  );

  static const DetectedLanguage japanese = DetectedLanguage(
    bcp47Tag: 'ja-JP',
    englishName: 'Japanese',
    nativeName: '日本語',
    femaleVoiceProfile: 'Native Japanese Female Voice',
  );

  static const DetectedLanguage korean = DetectedLanguage(
    bcp47Tag: 'ko-KR',
    englishName: 'Korean',
    nativeName: '한국어',
    femaleVoiceProfile: 'Native Korean Female Voice',
  );

  static const DetectedLanguage thai = DetectedLanguage(
    bcp47Tag: 'th-TH',
    englishName: 'Thai',
    nativeName: 'ไทย',
    femaleVoiceProfile: 'Native Thai Female Voice',
  );

  static const DetectedLanguage arabic = DetectedLanguage(
    bcp47Tag: 'ar-SA',
    englishName: 'Arabic',
    nativeName: 'العربية',
    femaleVoiceProfile: 'Native Arabic Female Voice',
    isRtl: true,
  );

  static const DetectedLanguage hindi = DetectedLanguage(
    bcp47Tag: 'hi-IN',
    englishName: 'Hindi',
    nativeName: 'हिन्दी',
    femaleVoiceProfile: 'Native Hindi Female Voice',
  );

  static const DetectedLanguage russian = DetectedLanguage(
    bcp47Tag: 'ru-RU',
    englishName: 'Russian',
    nativeName: 'Русский',
    femaleVoiceProfile: 'Native Russian Female Voice',
  );

  static const DetectedLanguage vietnamese = DetectedLanguage(
    bcp47Tag: 'vi-VN',
    englishName: 'Vietnamese',
    nativeName: 'Tiếng Việt',
    femaleVoiceProfile: 'Native Vietnamese Female Voice',
  );

  static const DetectedLanguage spanish = DetectedLanguage(
    bcp47Tag: 'es-ES',
    englishName: 'Spanish',
    nativeName: 'Español',
    femaleVoiceProfile: 'Native Spanish Female Voice',
  );

  static const DetectedLanguage french = DetectedLanguage(
    bcp47Tag: 'fr-FR',
    englishName: 'French',
    nativeName: 'Français',
    femaleVoiceProfile: 'Native French Female Voice',
  );

  static const DetectedLanguage german = DetectedLanguage(
    bcp47Tag: 'de-DE',
    englishName: 'German',
    nativeName: 'Deutsch',
    femaleVoiceProfile: 'Native German Female Voice',
  );

  static const DetectedLanguage indonesian = DetectedLanguage(
    bcp47Tag: 'id-ID',
    englishName: 'Indonesian',
    nativeName: 'Bahasa Indonesia',
    femaleVoiceProfile: 'Native Indonesian Female Voice',
  );

  // Strictly Traditional-only characters (excluding shared codepoints like 醒)
  // to distinguish zh-TW from zh-CN.
  static final RegExp _traditionalChineseMarkers = RegExp(
    r'[請後飲來嗎這們時間覺開關點雙體國語電聽說讀寫買賣東車馬鳥魚號無與為學應機醫藥溫剛鬧鐘響記別頭腦迷萬氣熱現見長門問間關還讓給對從會過進運動種發經頭]',
  );

  static final RegExp _japaneseKana = RegExp(r'[\u3040-\u309F\u30A0-\u30FF]');
  static final RegExp _koreanHangul = RegExp(
    r'[\uAC00-\uD7AF\u1100-\u11FF\u3130-\u318F]',
  );
  static final RegExp _cjkHan = RegExp(
    r'[\u4E00-\u9FFF\u3400-\u4DBF]',
  );
  static final RegExp _thaiScript = RegExp(r'[\u0E00-\u0E7F]');
  static final RegExp _arabicScript = RegExp(r'[\u0600-\u06FF\u0750-\u077F]');
  static final RegExp _devanagariScript = RegExp(r'[\u0900-\u097F]');
  static final RegExp _cyrillicScript = RegExp(r'[\u0400-\u04FF]');
  static final RegExp _vietnameseDiacritics = RegExp(
    r'[ăâđêôơưĂÂĐÊÔƠƯảẩẳẻểỉỏổởủửỷãẫẵẽễĩõỗỡũữỹạậặẹệịọộợụựỵắằẵặấầẫậếềễệốồỗộớờỡợứừữựẢẺỈỎỦỶÃẼĨÕŨỸẠẸỊỌỤỴ]',
  );

  static const Set<String> _englishStopwords = {
    'do',
    'not',
    'dont',
    'drink',
    'coffee',
    'first',
    'thing',
    'in',
    'the',
    'morning',
    'after',
    'waking',
    'wake',
    'up',
    'water',
    'before',
    'please',
    'your',
    'and',
    'take',
    'glass',
    'have',
    'wait',
    'minutes',
    'alarm',
    'remember',
  };

  static const Set<String> _spanishWords = {
    'no',
    'bebas',
    'beber',
    'tomar',
    'tomes',
    'café',
    'cafe',
    'mañana',
    'manana',
    'buenos',
    'días',
    'dias',
    'primero',
    'agua',
    'despertar',
    'por',
    'favor',
    'antes',
    'después',
  };

  static const Set<String> _frenchWords = {
    'ne',
    'bois',
    'boire',
    'pas',
    'bonjour',
    'matin',
    'café',
    'dabord',
    'eau',
    'réveil',
    'reveil',
    'avant',
    'après',
    'apres',
    'verre',
  };

  static const Set<String> _germanWords = {
    'nicht',
    'trinken',
    'trink',
    'kaffee',
    'morgen',
    'guten',
    'zuerst',
    'wasser',
    'aufwachen',
    'bitte',
    'kein',
    'keinen',
  };

  static const Set<String> _indonesianWords = {
    'jangan',
    'minum',
    'kopi',
    'pagi',
    'selamat',
    'bangun',
    'tidur',
    'air',
    'dulu',
    'terlebih',
    'dahulu',
  };

  /// Detects the primary spoken language and native female voice profile
  /// directly on-device from [text].
  static DetectedLanguage detect(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return english;
    }

    // 1. Japanese Hiragana/Katakana (checked before Han since Japanese mixes Kanji + Kana).
    if (_japaneseKana.hasMatch(trimmed)) {
      return japanese;
    }

    // 2. Korean Hangul.
    if (_koreanHangul.hasMatch(trimmed)) {
      return korean;
    }

    // 3. Mandarin Chinese (Simplified vs Traditional Han characters).
    if (_cjkHan.hasMatch(trimmed)) {
      if (_traditionalChineseMarkers.hasMatch(trimmed)) {
        return mandarinTraditional;
      }
      return mandarinSimplified;
    }

    // 4. Other non-Latin scripts.
    if (_thaiScript.hasMatch(trimmed)) {
      return thai;
    }
    if (_arabicScript.hasMatch(trimmed)) {
      return arabic;
    }
    if (_devanagariScript.hasMatch(trimmed)) {
      return hindi;
    }
    if (_cyrillicScript.hasMatch(trimmed)) {
      return russian;
    }

    // 5. Vietnamese distinctive tonal/vowel diacritics.
    if (_vietnameseDiacritics.hasMatch(trimmed)) {
      return vietnamese;
    }

    // 6. Latin-script lexical & character cues (normalize curly apostrophes first).
    final lower = trimmed
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('‘', "'");
    if (lower.contains('¿') || lower.contains('¡') || lower.contains('ñ')) {
      return spanish;
    }
    if (lower.contains('ß')) {
      return german;
    }
    if (lower.contains('œ') ||
        lower.contains("d'abord") ||
        lower.contains("l'eau") ||
        lower.contains("n'oublie")) {
      return french;
    }

    final tokens = lower
        .split(RegExp(r"[^\p{L}]+", unicode: true))
        .where((w) => w.isNotEmpty)
        .toList();

    int enScore = 0;
    int esScore = 0;
    int frScore = 0;
    int deScore = 0;
    int idScore = 0;

    for (final token in tokens) {
      if (_englishStopwords.contains(token)) enScore++;
      if (_spanishWords.contains(token)) esScore++;
      if (_frenchWords.contains(token)) frScore++;
      if (_germanWords.contains(token)) deScore++;
      if (_indonesianWords.contains(token)) idScore++;
    }

    if (RegExp(r'[äöü]').hasMatch(lower)) deScore += 2;
    if (RegExp(r'[àâçèêëîïôùû]').hasMatch(lower)) frScore += 2;
    if (RegExp(r'[áéíóú]').hasMatch(lower)) esScore += 1;

    final maxForeignScore = [esScore, frScore, deScore, idScore]
        .reduce((a, b) => a >= b ? a : b);
    if (maxForeignScore >= 2 && maxForeignScore > enScore) {
      if (idScore == maxForeignScore) return indonesian;
      if (deScore == maxForeignScore) return german;
      if (frScore == maxForeignScore) return french;
      if (esScore == maxForeignScore) return spanish;
    }

    return english;
  }
}
