import '../../search/boolean_query_engine.dart';

enum RousegridSettingsSectionKind {
  about,
  alarmAndNotificationHealth,
  howTo,
  legalAndLicenses,
  lightOrDarkMode,
  markdownNotesFolderAndLiveSync,
  maxAlertTimeLimit,
  offlineDataPortability,
  optionalStudioNeuralVoicePreCache,
  privacyAndSecurity,
  regionTimeZoneAndDaylightSavingSync,
  reportAConcern,
  searchOperatorAndCommandReference,
  shortcutKeys,
  zeroPiiLocalFirstPrivacy,
}

class RousegridHowToGuideEntry extends SearchableRecord {
  const RousegridHowToGuideEntry({
    required super.id,
    required super.title,
    required super.body,
    super.tags = const <String>[],
  }) : super(section: 'howto');
}

class RousegridOperatorSyntaxRow {
  const RousegridOperatorSyntaxRow({
    required this.syntax,
    required this.behavior,
    required this.example,
  });

  final String syntax;
  final String behavior;
  final String example;
}

class RousegridOperatorCategoryEntry extends SearchableRecord {
  const RousegridOperatorCategoryEntry({
    required super.id,
    required super.title,
    required this.rows,
    required super.body,
    super.tags = const <String>[],
  }) : super(section: 'reference');

  final List<RousegridOperatorSyntaxRow> rows;
}

class RousegridSettingsSectionEntry extends SearchableRecord {
  const RousegridSettingsSectionEntry({
    required this.kind,
    required super.id,
    required super.title,
    required super.body,
    required super.section,
    super.tags = const <String>[],
    super.fields = const <String, String>{},
  });

  final RousegridSettingsSectionKind kind;
}

/// Canonical Diemleaf-aligned Settings catalog personalized to Rousegrid and
/// sorted strictly alphabetically (`A -> Z`) below the fixed top
/// `'Search Settings'` button.
class RousegridSettingsCatalog {
  const RousegridSettingsCatalog._();

  static const String docsUrl = 'https://crispvanelabs.com/rousegrid/docs';
  static const String privacyUrl =
      'https://crispvanelabs.com/rousegrid/privacy';
  static const String supportUrl =
      'https://crispvanelabs.com/rousegrid/support';
  static const String legalUrl = 'https://crispvanelabs.com/rousegrid/legal';

  static List<RousegridHowToGuideEntry> get alphabeticalHowToGuides {
    final guides = List<RousegridHowToGuideEntry>.from(_howToGuides);
    guides.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return guides;
  }

  static List<RousegridOperatorCategoryEntry>
  get alphabeticalOperatorCategories {
    final categories = List<RousegridOperatorCategoryEntry>.from(
      _operatorCategories,
    );
    categories.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return categories;
  }

  static List<RousegridSettingsSectionEntry> get alphabeticalSections {
    final howToJoined = alphabeticalHowToGuides
        .map((g) => '${g.title}\n${g.body}')
        .join('\n\n');
    final referenceJoined = alphabeticalOperatorCategories
        .map((c) => '${c.title}\n${c.body}')
        .join('\n\n');

    final sections = <RousegridSettingsSectionEntry>[
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.about,
        id: 'about',
        title: 'About',
        section: 'about',
        tags: ['version', 'rousegrid', 'app', 'overview', 'offline'],
        body:
            'Rousegrid — Multilingual Wake-Up Spoken Action Reminder Alarm\n'
            'Version: 1.0.0\n'
            'Package: com.crispvanelabs.rousegrid\n'
            'Target Platforms: Android 16/17, iOS, iPadOS & macOS\n'
            'Storage Engine: Single-Instance Markdown '
            '(Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md) + '
            'Hardware Keychain / Android Keystore\n'
            'Offline Default: 100% Offline Local-First\n'
            'Documentation: https://crispvanelabs.com/rousegrid/docs',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.alarmAndNotificationHealth,
        id: 'alarm_and_notification_health',
        title: 'Alarm & Notification Health',
        section: 'health',
        tags: [
          'alarm',
          'notification',
          'exact',
          'permission',
          'volume',
          'focus',
          'dnd',
          'do-not-disturb',
        ],
        body:
            'Inspect and refresh OS exact-alarm and notification permissions, '
            'phone hardware volume synchronization, and the active Focus Mode '
            'or Do Not Disturb suppression status.',
      ),
      RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.howTo,
        id: 'how_to',
        title: 'How To',
        section: 'howto',
        tags: const [
          'guide',
          'usage',
          'tutorial',
          'chime',
          'voice',
          'mandarin',
          'calendar',
          'numpad',
          'markdown',
          'search',
        ],
        body: howToJoined,
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.legalAndLicenses,
        id: 'legal_and_licenses',
        title: 'Legal & Licenses',
        section: 'legal',
        tags: [
          'license',
          'mit',
          'bsd',
          'flutter',
          'trademark',
          'acl',
          'consumer',
          'copyright',
        ],
        body:
            'Application License: MIT License (Copyright 2026 CrispVane Labs / '
            'Rousegrid Contributors). Brand names, logos, and icons are '
            'reserved.\n'
            'Third-Party Open-Source Components: Flutter SDK & Dart Runtime '
            '(BSD 3-Clause License), Cupertino Icons (MIT License), Android '
            'Framework & Apple Foundation/AVFoundation/UserNotifications SDKs. '
            'Zero third-party tracking or advertising SDKs are bundled.\n'
            'Statutory Consumer Guarantees: Nothing in these terms excludes, '
            'restricts, or modifies non-excludable consumer guarantees under '
            'the Australian Consumer Law (Competition and Consumer Act 2010).\n'
            'Legal Notices: https://crispvanelabs.com/rousegrid/legal',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.lightOrDarkMode,
        id: 'light_or_dark_mode',
        title: 'Light or Dark mode',
        section: 'appearance',
        tags: ['theme', 'dark', 'light', 'auto', 'system', 'monochrome', 'bw'],
        body:
            'Switch Rousegrid’s pure high-contrast Black & White monochrome '
            'theme among Auto (System), Dark (#000000 canvas), and Light '
            '(#FFFFFF canvas) with dynamic button outlines.',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.markdownNotesFolderAndLiveSync,
        id: 'markdown_notes_folder_and_live_sync',
        title: 'Markdown Notes Folder & Live Sync',
        section: 'markdown',
        tags: [
          'markdown',
          'documents',
          'folder',
          'cloud',
          'drive',
          'onedrive',
          'dropbox',
          'icloud',
          'sync',
          'polling',
        ],
        body:
            'Saves your Preset Spoken Reminder Messages to '
            'Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md in your default '
            'device Documents folder or a chosen Cloud Drive folder with '
            'bidirectional live sync and under-one-second (500 ms) polling.',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.maxAlertTimeLimit,
        id: 'max_alert_time_limit',
        title: 'Max Alert Time Limit',
        section: 'timelimit',
        tags: [
          'max',
          'limit',
          'minutes',
          '30',
          'numpad',
          'number-pad',
          'cutoff',
          'timeout',
          'timer',
        ],
        body:
            'Configure the maximum alert time limit (1–180 minutes, default '
            '30 mins) via the auto-highlighted in-app number pad before '
            'Rousegrid automatically stops a ringing wake-up audio alert.',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.offlineDataPortability,
        id: 'offline_data_portability',
        title: 'Offline Data Portability',
        section: 'portability',
        tags: ['export', 'import', 'backup', 'restore', 'json', 'markdown'],
        body:
            'Export all local Preset Spoken Reminder Messages, wake-up '
            'calendar schedules, max alert time limit, and output mode to a '
            'portable UTF-8 JSON backup file (or import a JSON backup or '
            'Markdown reminder file) 100% offline with zero API keys or PII.',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.optionalStudioNeuralVoicePreCache,
        id: 'optional_studio_neural_voice_pre_cache',
        title: 'Optional: Custom Text Studio Neural Voice (Kore) Pre-Cache',
        section: 'neural',
        tags: [
          'optional',
          'neural',
          'kore',
          'voice',
          'pre-cache',
          'gemini',
          'tts',
          'api',
          'key',
          'consent',
          'offline',
        ],
        body:
            '100% offline by default. Enable only if you wish to pre-cache '
            'custom text with your own free-tier Gemini TTS API key stored '
            'in Apple Keychain or Android Keystore, or clear cached audio '
            'and reset local data.',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.privacyAndSecurity,
        id: 'privacy_and_security',
        title: 'Privacy & Security',
        section: 'privacy',
        tags: [
          'zero-pii',
          'masvs',
          'keychain',
          'keystore',
          'consent',
          'kore',
          'adm',
          'offline',
        ],
        body:
            '1. Local-First Zero-PII Architecture: All wake-up messages, '
            'schedules, and Boolean searches run locally with zero user '
            'accounts, zero analytics, and zero advertising identifiers.\n'
            '2. Hardware Keychain & Android Keystore Isolation: Optional '
            'user-supplied Gemini TTS API keys are isolated in Apple Keychain '
            'or Android Keystore AES-256-GCM and never written to backups.\n'
            '3. OWASP MASVS v2.1 Hardening: Non-exported alarm receivers, '
            '2,048-byte Boolean search parser bounds, 280-character message '
            'caps, and a strict 2 MB import ceiling.\n'
            '4. Synthetic Voice Consent (APP 1.7–1.9 & EU AI Act Art. 50): '
            'Bundled Kore voices and on-device female TTS run 100% offline; '
            'custom neural pre-caching runs only with explicit opt-in.\n'
            'Privacy Policy: https://crispvanelabs.com/rousegrid/privacy',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.regionTimeZoneAndDaylightSavingSync,
        id: 'region_time_zone_and_daylight_saving_sync',
        title: 'Region, Time Zone & Daylight Saving Sync',
        section: 'timezone',
        tags: ['timezone', 'region', 'dst', 'daylight', 'iana', 'utc', 'clock'],
        body:
            'Automatically tracks your device’s active IANA time zone and '
            'Daylight Saving Time transitions so armed wake-up alarms fire at '
            'the exact local wall-clock minute across travel and DST shifts.',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.reportAConcern,
        id: 'report_a_concern',
        title: 'Report a Concern',
        section: 'support',
        tags: [
          'support',
          'feedback',
          'accessibility',
          'wcag',
          'security',
          'vulnerability',
          'cra',
        ],
        body:
            'Rousegrid never transmits telemetry or crash logs automatically. '
            'To report a usability bug, WCAG 2.2 AA accessibility issue, or '
            'coordinated security disclosure (EU Cyber Resilience Act Art. 14 '
            '24h/72h cadence), contact our official support page at '
            'https://crispvanelabs.com/rousegrid/support without attaching '
            'personal schedule files.',
      ),
      RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.searchOperatorAndCommandReference,
        id: 'search_operator_and_command_reference',
        title: 'Search Operator & Command Reference',
        section: 'reference',
        tags: const [
          'boolean',
          'operators',
          'and',
          'or',
          'not',
          'around',
          'wildcard',
          'phrase',
          'tag',
          'lang',
        ],
        body: referenceJoined,
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.shortcutKeys,
        id: 'shortcut_keys',
        title: 'Shortcut Keys',
        section: 'shortcuts',
        tags: [
          'shortcut',
          'shortcuts',
          'hotkey',
          'hotkeys',
          'keyboard',
          'keybinding',
          'keybindings',
          'assign',
          'unassigned',
        ],
        body:
            'Assign, change, or clear keyboard shortcut keys for every '
            'element and function in Rousegrid (sorted alphabetically). '
            'Vanilla default on first startup: no shortcut keys are assigned.',
      ),
      const RousegridSettingsSectionEntry(
        kind: RousegridSettingsSectionKind.zeroPiiLocalFirstPrivacy,
        id: 'zero_pii_local_first_privacy',
        title: 'Zero-PII Local-First Privacy',
        section: 'zero-pii',
        tags: ['zero-pii', 'local-first', 'reset', 'clear', 'cache', 'offline'],
        body:
            'Your preset spoken reminder messages, wake-up schedules, Markdown '
            'notes, and Boolean search queries remain 100% local on your '
            'device or in the folder you explicitly select. Zero analytics, '
            'zero ad SDKs, and zero personal identifiers are collected.',
      ),
    ];

    sections.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return sections;
  }

  static const List<RousegridHowToGuideEntry> _howToGuides = [
    RousegridHowToGuideEntry(
      id: 'alternating_chime_and_spoken_loop',
      title: 'Alternating Chime & Spoken Reminder Loop',
      tags: ['chime', 'loop', 'two-seconds', 'volume', 'vibration'],
      body:
          'When triggered or scheduled, Rousegrid rings 2 non-verbal alarm '
          'sounds twice, pauses for 2 seconds of silence, speaks your saved '
          'preset message(s) aloud on a continuous loop with a 2-second '
          'silence pause, then rings 2 non-verbal alarm sounds twice again and '
          'repeats the cycle until you tap STOP ALARM or reach the max time '
          'limit. Audio volume syncs live with your phone’s volume buttons, '
          'and Output Mode toggles among Audible Only, Audible + Vibration, '
          'and Vibration Only.',
    ),
    RousegridHowToGuideEntry(
      id: 'boolean_search_and_quick_filtering',
      title: 'Boolean Search & Quick Filtering',
      tags: ['search', 'boolean', 'filter', 'operators'],
      body:
          'Use Search Preset Messages inside Edit Alarm (directly above the '
          'active Preset Spoken Reminder Message textbox) or Search Settings '
          'at the top of Settings to filter live in volatile RAM using AND, '
          'OR / |, NOT / -exclude, ( ) grouping, "exact phrases", prefix*, '
          'AROUND(N), #tags, and lang: qualifiers.',
    ),
    RousegridHowToGuideEntry(
      id: 'edit_alarm_scheduling',
      title: 'Edit Alarm Scheduling',
      tags: ['calendar', 'schedule', 'time-travel', 'preset'],
      body:
          'Tap Edit Alarm (or the alarm date/time) in Daily Wake-Up Alarm '
          'to open the integrated Diemleaf alarm & preset message editor: '
          'enter '
          'times via the auto-highlighted Set Time number pad, jump across '
          'months/years via Time Travel (e.g., "Dec 2027" or "+2 weeks"), '
          'choose among the 4 Alert modes, search/edit/add/delete/activate up '
          'to 88 Preset Spoken Reminder Messages, or use '
          'two-step Delete -> Confirm Deletion.',
    ),
    RousegridHowToGuideEntry(
      id: 'focus_mode_and_do_not_disturb_suppression_limit',
      title: 'Focus Mode & Do Not Disturb Suppression Limit',
      tags: ['focus', 'dnd', 'do-not-disturb', 'mute', 'suppression'],
      body:
          'Rousegrid enforces a strict quiet-hours safety boundary: whenever '
          'Focus Mode on iOS or Do Not Disturb on Android, iPadOS, macOS, '
          'Windows, or other devices is turned ON, Rousegrid will not sound, '
          'will not vibrate, and shows zero visual notification pop-ups.',
    ),
    RousegridHowToGuideEntry(
      id: 'markdown_notes_folder_and_sub_second_live_sync',
      title: 'Markdown Notes Folder & Sub-Second Live Sync',
      tags: ['markdown', 'documents', 'cloud', 'sync', '500ms'],
      body:
          'Every saved Preset Spoken Reminder Message is automatically stored '
          'as Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md inside your '
          'default device Documents folder. Tap Choose Folder to bind Google '
          'Drive, OneDrive, Dropbox, iCloud Drive, or any custom folder with '
          'bidirectional live sync and 500 ms (< 1 second) polling.',
    ),
    RousegridHowToGuideEntry(
      id: 'max_alert_time_limit_number_pad',
      title: 'Max Alert Time Limit Number Pad',
      tags: ['numpad', 'minutes', '30-mins', 'select-all', 'cutoff'],
      body:
          'Open Settings -> Max Alert Time Limit -> Set Max Time Limit '
          '(Number Pad) to set how many minutes (1–180 mins, default 30 mins) '
          'the alarm may ring before stopping automatically. The current '
          'minute value auto-highlights (Select All) on open so typing a new '
          'digit replaces it immediately.',
    ),
    RousegridHowToGuideEntry(
      id: 'multilingual_preset_messages_add_delete_preview',
      title: 'Multilingual Preset Messages (Add, Delete & Preview Voice)',
      tags: ['preset', 'add', 'delete', 'preview', 'multilingual', 'mandarin'],
      body:
          'Type your wake-up action message in any language (such as English '
          'or Mandarin Chinese) and tap Preview Voice to hear the personalized '
          'native female speaker voice. Tap Add below any textbox to add '
          'additional spoken reminders, or tap Delete next to Add on the 2nd+ '
          'textbox to remove an extra reminder.',
    ),
    RousegridHowToGuideEntry(
      id: 'shortcut_keys_guide',
      title: 'Shortcut Keys',
      tags: [
        'shortcut',
        'shortcuts',
        'hotkey',
        'hotkeys',
        'keyboard',
        'keybinding',
        'alphabetical',
        'unassigned',
      ],
      body:
          'Lists all shortcut keys for all parts of Rousegrid alphabetically. '
          'Default on vanilla installation / first startup: no shortcut keys '
          'are assigned (Unassigned). Assign or change shortcut keys for any '
          'element in Settings -> Shortcut Keys.',
    ),
  ];

  static const List<RousegridOperatorCategoryEntry> _operatorCategories = [
    RousegridOperatorCategoryEntry(
      id: 'core_boolean',
      title: 'Core Boolean',
      tags: ['and', 'or', 'not', 'parentheses', 'phrase', 'exclude'],
      body:
          'AND implicit space, OR |, NOT -term, ( ) grouping, "exact phrase" '
          'coffee AND water, (coffee OR 咖啡) AND NOT tea, "two seconds"',
      rows: [
        RousegridOperatorSyntaxRow(
          syntax: 'AND  (or space)',
          behavior:
              'Both terms must match (space between words means implicit AND).',
          example: 'coffee water',
        ),
        RousegridOperatorSyntaxRow(
          syntax: 'OR   |',
          behavior:
              'Either term matches (supports uppercase OR or the pipe | symbol).',
          example: 'coffee OR 咖啡   |   mandarin | english',
        ),
        RousegridOperatorSyntaxRow(
          syntax: 'NOT   -term',
          behavior: 'Excludes any preset message or setting matching the term.',
          example: 'water -coffee   |   alarm NOT tea',
        ),
        RousegridOperatorSyntaxRow(
          syntax: '( ... )',
          behavior: 'Groups sub-expressions to override default precedence.',
          example: '(coffee OR 咖啡) AND water',
        ),
        RousegridOperatorSyntaxRow(
          syntax: '"exact phrase"',
          behavior: 'Matches consecutive words in exact order.',
          example: '"drink water"   |   "two seconds"',
        ),
      ],
    ),
    RousegridOperatorCategoryEntry(
      id: 'scoped_fields',
      title: 'Scoped Fields',
      tags: ['lang', 'section', 'index', 'status', 'intitle', 'inbody'],
      body:
          'lang:zh lang:mandarin section:privacy index:2 is:saved is:unsaved '
          'intitle:alarm inbody:water',
      rows: [
        RousegridOperatorSyntaxRow(
          syntax: 'lang:<language>',
          behavior:
              'Filters preset messages by auto-detected language name or BCP-47 tag.',
          example: 'lang:zh   |   lang:mandarin   |   lang:en',
        ),
        RousegridOperatorSyntaxRow(
          syntax: 'index:<number>',
          behavior:
              'Matches a specific 1-based Preset Spoken Reminder Message textbox.',
          example: 'index:1   |   index:2',
        ),
        RousegridOperatorSyntaxRow(
          syntax: 'is:saved  /  is:unsaved',
          behavior:
              'Filters preset message textboxes by whether edits are saved to disk.',
          example: 'is:unsaved   |   is:saved AND water',
        ),
        RousegridOperatorSyntaxRow(
          syntax: 'section:<name>  /  intitle:<word>',
          behavior:
              'Restricts matches to a Settings section slug or heading title.',
          example: 'section:privacy   |   intitle:markdown',
        ),
      ],
    ),
    RousegridOperatorCategoryEntry(
      id: 'tags_and_triage',
      title: 'Tags & Triage',
      tags: ['hashtag', 'tag', 'has:tag', 'is:untagged'],
      body: '#tag tag:morning has:tag is:untagged',
      rows: [
        RousegridOperatorSyntaxRow(
          syntax: '#tag  /  tag:<name>',
          behavior: 'Matches an exact inline #hashtag in a preset or section.',
          example: '#morning   |   tag:masvs',
        ),
        RousegridOperatorSyntaxRow(
          syntax: 'has:tag',
          behavior: 'Matches entries that carry at least one #tag.',
          example: 'has:tag AND water',
        ),
        RousegridOperatorSyntaxRow(
          syntax: 'is:untagged',
          behavior: 'Matches entries with zero hashtags for quick triage.',
          example: 'is:untagged',
        ),
      ],
    ),
    RousegridOperatorCategoryEntry(
      id: 'wildcard_and_proximity',
      title: 'Wildcard & Proximity',
      tags: ['prefix', 'wildcard', 'around', 'proximity'],
      body: 'prefix* vibrat* water* AROUND(N) coffee AROUND(4) water',
      rows: [
        RousegridOperatorSyntaxRow(
          syntax: 'prefix*',
          behavior: 'Prefix wildcard matching any word starting with prefix.',
          example: 'vibrat*   |   water*',
        ),
        RousegridOperatorSyntaxRow(
          syntax: 'termA AROUND(N) termB',
          behavior:
              'Word-proximity match where termA and termB appear within N words.',
          example: 'coffee AROUND(4) water',
        ),
      ],
    ),
  ];
}
