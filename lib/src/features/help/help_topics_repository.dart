import 'package:flutter/foundation.dart';

import '../../search/boolean_query_engine.dart';
import '../../shortcuts/shortcut_keys_model.dart';

/// Canonical Help menu items defined by the Master Blueprint:
/// - `Search Help` fixed at top
/// - Remaining items sorted strictly alphabetically below `Search Help`
/// - `About` omitted from `Help` on macOS and Windows (where `About Rousegrid`
///   resides under the `<App Name>` menu), and included alphabetically on mobile.
class HelpTopicEntry extends SearchableRecord {
  const HelpTopicEntry({
    required super.id,
    required super.title,
    required super.body,
    required super.section,
    super.tags = const <String>[],
    super.fields = const <String, String>{},
  });
}

class HelpTopicsRepository {
  const HelpTopicsRepository._();

  static const HelpTopicEntry aboutEntry = HelpTopicEntry(
    id: 'about',
    title: 'About',
    section: 'about',
    tags: ['version', 'rousegrid', 'app', 'overview'],
    fields: {'status': 'active'},
    body: 'Rousegrid v1.0.0 — Zero-PII, local-first multilingual wake-up '
        'spoken action reminder alarm app. Designed to overcome post-wake '
        'sleep inertia ("morning brain fog") using two non-verbal alarm '
        'sounds played twice followed by a recurring language-personalized '
        'female spoken message and 2-second pause.',
  );

  static const List<HelpTopicEntry> coreAlphabeticalEntries = [
    HelpTopicEntry(
      id: 'features_and_usage',
      title: 'Features and Usage guide',
      section: 'usage',
      tags: ['voice', 'mandarin', 'chime', 'numpad', 'vibration', 'schedule'],
      fields: {'lang': 'multilingual'},
      body: '1. Type your wake-up action message in any language (e.g., '
          'English or Mandarin Chinese); Rousegrid automatically personalizes '
          'the lifelike female voice to match the typed language.\n'
          '2. When triggered or scheduled, Rousegrid rings 2 non-verbal '
          'alarm sounds twice, pauses for two seconds of silence, speaks '
          'your saved preset message aloud, pauses for two seconds of '
          'silence, and repeats the full cycle continuously until stopped.\n'
          '3. Use the in-app 0–9 number pad to set the maximum alert time '
          'limit (default: 30 mins).\n'
          '4. Toggle among Audible Only, Audible + Vibration, or Vibration '
          'Only (0 dB silent speaker).',
    ),
    HelpTopicEntry(
      id: 'insert_search_operator',
      title: 'Insert Search Operator',
      section: 'operators',
      tags: ['boolean', 'search', 'filter', 'tockslip', 'sheafmark'],
      body: 'Tap any operator chip inside Search Help to insert Boolean '
          'operators (AND, OR, NOT), parentheses grouping (...), exact phrase '
          'quotes "...", exclusion prefix -, prefix wildcard *, or field '
          'qualifiers (section:usage, section:privacy, tag:voice).',
    ),
    HelpTopicEntry(
      id: 'legal_and_licenses',
      title: 'Legal & Licenses',
      section: 'legal',
      tags: ['mit', 'trademark', 'acl', 'consumer', 'copyright'],
      body: 'Source code is licensed under the MIT License (Copyright 2026 '
          'Rousegrid Contributors). Brand names, logos, and app icons are '
          'reserved under TRADEMARK_NOTICE.md. Nothing excludes non-excludable '
          'statutory consumer guarantees under the Australian Consumer Law.',
    ),
    HelpTopicEntry(
      id: 'privacy_and_security',
      title: 'Privacy & Security',
      section: 'privacy',
      tags: ['zero-pii', 'offline', 'adm', 'masvs', 'cra'],
      body: 'Rousegrid uses a 100% local-first, zero-PII design with no user '
          'accounts, analytics, or advertising trackers. Per Australian '
          'Privacy Act APP 1.7–1.9, Rousegrid performs zero automated '
          'decision-making on personal data. Hardened to OWASP MASVS v2.1.',
    ),
    HelpTopicEntry(
      id: 'report_a_concern',
      title: 'Report a Concern',
      section: 'support',
      tags: ['security', 'vulnerability', 'feedback', 'cra'],
      body: 'For functional issues, use the official store support channel. '
          'For security vulnerabilities, please follow SECURITY.md coordinated '
          'disclosure via Private Vulnerability Reporting (24h/72h EU Cyber '
          'Resilience Act Art. 14 acknowledgement cadence).',
    ),
    HelpTopicEntry(
      id: 'search_operator_reference',
      title: 'Search Operator & Command Reference',
      section: 'reference',
      tags: ['boolean', 'and', 'or', 'not', 'wildcard', 'phrase'],
      body: 'Supported Boolean & operator syntax (Tockslip / Sheafmark '
          'standard):\n'
          '• A AND B (or A B) — matches topics containing both terms.\n'
          '• A OR B — matches topics containing either term.\n'
          '• NOT B (or -B) — excludes topics containing B.\n'
          '• (A OR B) AND C — groups Boolean expressions.\n'
          '• "two seconds" — matches an exact multi-word phrase.\n'
          '• vibrat* — matches words starting with vibrat.\n'
          '• section:privacy or tag:voice — scopes search to a field.',
    ),
    HelpTopicEntry(
      id: 'third_party_notices',
      title: 'Third Party Notices & Consent',
      section: 'notices',
      tags: ['oss', 'flutter', 'ai-disclosure', 'consent', 'kore'],
      body: 'Built with Flutter SDK & Material UI (BSD 3-Clause) and Cupertino '
          'Icons (MIT). Synthetic Voice Disclosure (EU AI Act Art. 50 & Apple '
          '5.1.2(i)): Bundled Kore female voice presets and on-device speech '
          'run 100% offline. Optional custom-text Gemini TTS pre-caching '
          'transmits text only when you explicitly toggle consent ON and '
          'provide your own local API key.',
    ),
  ];

  /// Builds the alphabetical `Shortcut Keys` Help guide reflecting live
  /// [shortcutBindings] (or the vanilla all-Unassigned default when omitted).
  static HelpTopicEntry shortcutKeysEntry({
    RousegridShortcutBindings? shortcutBindings,
  }) {
    final bindings = shortcutBindings ?? const RousegridShortcutBindings.empty();
    return HelpTopicEntry(
      id: 'shortcut_keys',
      title: 'Shortcut Keys',
      section: 'shortcuts',
      tags: const [
        'shortcut',
        'shortcuts',
        'hotkey',
        'hotkeys',
        'keyboard',
        'keybinding',
        'alphabetical',
        'unassigned',
      ],
      body: bindings.formatAlphabeticalGuideText(),
    );
  }

  /// Returns the strictly alphabetized `Help` menu items below `Search Help`
  /// for [platform], enforcing the macOS & Windows `About` placement exception.
  static List<HelpTopicEntry> entriesForPlatform(
    TargetPlatform platform, {
    RousegridShortcutBindings? shortcutBindings,
  }) {
    final isDesktopAboutException =
        platform == TargetPlatform.macOS || platform == TargetPlatform.windows;
    final items = <HelpTopicEntry>[
      if (!isDesktopAboutException) aboutEntry,
      ...coreAlphabeticalEntries,
      shortcutKeysEntry(shortcutBindings: shortcutBindings),
    ];
    items.sort(
      (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
    );
    return items;
  }
}
