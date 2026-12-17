import 'package:material_ui/material_ui.dart';

import '../../alarm/alert_time_limit_model.dart';
import '../../interop/preset_markdown_codec.dart';
import '../../search/boolean_query_engine.dart';
import '../../shortcuts/shortcut_key_capture_dialog.dart';
import '../../shortcuts/shortcut_keys_model.dart';
import '../../theme/keyboard_dismiss_helper.dart';
import '../../theme/rousegrid_monochrome_theme.dart';
import '../preset_message/preset_message_controller.dart';
import '../time_limit/max_time_limit_number_pad_dialog.dart';
import 'rousegrid_settings_catalog.dart';

Future<void> openRousegridSettingsScreen({
  required BuildContext context,
  required PresetMessageController controller,
  required bool Function() isAlarmRingingGetter,
  required Future<void> Function(BuildContext settingsContext)
  onRequestClearLocalData,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (routeContext) {
        return RousegridSettingsScreen(
          controller: controller,
          isAlarmRingingGetter: isAlarmRingingGetter,
          onRequestClearLocalData: onRequestClearLocalData,
        );
      },
    ),
  );
}

class RousegridSettingsScreen extends StatefulWidget {
  const RousegridSettingsScreen({
    super.key,
    required this.controller,
    required this.isAlarmRingingGetter,
    required this.onRequestClearLocalData,
  });

  final PresetMessageController controller;
  final bool Function() isAlarmRingingGetter;
  final Future<void> Function(BuildContext settingsContext)
  onRequestClearLocalData;

  @override
  State<RousegridSettingsScreen> createState() =>
      _RousegridSettingsScreenState();
}

class _RousegridSettingsScreenState extends State<RousegridSettingsScreen> {
  late final TextEditingController _searchController;
  late final TextEditingController _apiKeyTextController;
  String _settingsQuery = '';
  bool _searchSettingsExpanded = false;
  bool _showOperatorChips = false;
  final Set<String> _expandedSections = <String>{};
  final Set<String> _expandedHowToGuides = <String>{};
  final Set<String> _expandedOperatorCategories = <String>{};
  String? _portabilityStatusMessage;
  String? _shortcutStatusMessage;

  static const List<MapEntry<String, String>> _quickOperatorChips = [
    MapEntry('AND', ' AND '),
    MapEntry('OR', ' OR '),
    MapEntry('NOT', 'NOT '),
    MapEntry('"phrase"', '"two seconds"'),
    MapEntry('(group)', '(dark OR markdown) '),
    MapEntry('-exclude', '-trademark '),
    MapEntry('prefix*', 'vibrat*'),
    MapEntry('AROUND(4)', 'coffee AROUND(4) water'),
    MapEntry('section:', 'section:privacy'),
  ];

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _apiKeyTextController = TextEditingController(
      text: widget.controller.userApiKey,
    );
    widget.controller.addListener(_syncApiKeyFromController);
  }

  void _syncApiKeyFromController() {
    if (_apiKeyTextController.text != widget.controller.userApiKey) {
      _apiKeyTextController.text = widget.controller.userApiKey;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncApiKeyFromController);
    _searchController.dispose();
    _apiKeyTextController.dispose();
    super.dispose();
  }

  void _insertOperatorSnippet(String snippet) {
    final current = _searchController.text;
    final next = current.isEmpty
        ? snippet.trimLeft()
        : (current.endsWith(' ') || snippet.startsWith(' ')
              ? '$current$snippet'
              : '$current $snippet');
    setState(() {
      _settingsQuery = next;
      _searchSettingsExpanded = true;
      _searchController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    });
  }

  void _toggleSetEntry(Set<String> target, String key) {
    RousegridKeyboardDismiss.hide(context);
    setState(() {
      if (target.contains(key)) {
        target.remove(key);
      } else {
        target.add(key);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final isRinging = widget.isAlarmRingingGetter();
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final isLight = theme.brightness == Brightness.light;

        final allSections = RousegridSettingsCatalog.alphabeticalSections;
        final trimmedQuery = _settingsQuery.trim();
        final visibleSections = trimmedQuery.isEmpty
            ? allSections
            : BooleanQueryEngine.filter(
                records: allSections,
                query: trimmedQuery,
              );
        final singleMatchAutoExpand =
            trimmedQuery.isNotEmpty && visibleSections.length == 1;
        final isSearchBoxActive =
            _searchSettingsExpanded || trimmedQuery.isNotEmpty;

        return Scaffold(
          key: const Key('rousegrid_unified_settings_screen'),
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Semantics(
              header: true,
              child: const Text('Settings'),
            ),
            centerTitle: false,
            actions: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: IconButton(
                  key: const Key('close_settings_screen_button'),
                  tooltip: 'Close Settings',
                  style: RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                    isLight: isLight,
                    isTapped: ctrl.isButtonTapped(
                      'close_settings_screen_button',
                    ),
                  ),
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    ctrl.markButtonTapped('close_settings_screen_button');
                    RousegridKeyboardDismiss.hide(context);
                    Navigator.of(context).pop();
                  },
                ),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: GestureDetector(
            key: const Key('settings_keyboard_dismiss_detector'),
            behavior: HitTestBehavior.translucent,
            onTap: () => RousegridKeyboardDismiss.hide(context),
            child: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    children: [
                      // 1. Fixed First Nested Button at Top: 'Search Settings' (Diemleaf standard)
                      _NestedSettingsMenuButton(
                        buttonKey: const Key('settings_search_toggle_button'),
                        title: 'Search Settings',
                        expanded: isSearchBoxActive,
                        onTap: () {
                          if (_searchSettingsExpanded) {
                            RousegridKeyboardDismiss.hide(context);
                          }
                          setState(() {
                            if (_searchSettingsExpanded &&
                                _settingsQuery.isNotEmpty) {
                              _settingsQuery = '';
                              _searchController.clear();
                            }
                            _searchSettingsExpanded = !_searchSettingsExpanded;
                          });
                        },
                      ),
                    if (isSearchBoxActive) ...[
                      const SizedBox(height: 8),
                      _SettingsSectionCard(
                        cardKey: const Key('settings_search_card'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: const Key('settings_search_textfield'),
                              controller: _searchController,
                              onTapOutside:
                                  RousegridKeyboardDismiss.onTextFieldTapOutside,
                              onChanged: (value) {
                                setState(() {
                                  _settingsQuery = value;
                                });
                              },
                              decoration: InputDecoration(
                                labelText:
                                    'Search Settings, How To & Reference',
                                hintText:
                                    'e.g. dark mode, export, boolean, folder, alarm, dnd',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_settingsQuery.isNotEmpty)
                                      IconButton(
                                        key: const Key(
                                          'clear_settings_search_button',
                                        ),
                                        tooltip: 'Clear Settings search',
                                        style:
                                            RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                                              isLight: isLight,
                                              isTapped: ctrl.isButtonTapped(
                                                'clear_settings_search_button',
                                              ),
                                            ),
                                        icon: const Icon(Icons.close),
                                        onPressed: () {
                                          ctrl.markButtonTapped(
                                            'clear_settings_search_button',
                                          );
                                          setState(() {
                                            _settingsQuery = '';
                                            _searchController.clear();
                                          });
                                        },
                                      ),
                                    IconButton(
                                      key: const Key(
                                        'toggle_settings_operator_bar_button',
                                      ),
                                      tooltip:
                                          'Toggle Insert Search Operator chips',
                                      style:
                                          RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                                            isLight: isLight,
                                            isTapped: _showOperatorChips,
                                          ),
                                      icon: Icon(
                                        _showOperatorChips
                                            ? Icons.expand_less
                                            : Icons.tune,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _showOperatorChips =
                                              !_showOperatorChips;
                                        });
                                      },
                                    ),
                                  ],
                                ),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            if (_showOperatorChips) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final chip in _quickOperatorChips)
                                    MonochromeTrackableActionChip(
                                      chipKey: Key(
                                        'settings_insert_operator_chip_${chip.key}',
                                      ),
                                      label: chip.key,
                                      isTapped: ctrl.isButtonTapped(
                                        'settings_insert_operator_chip_${chip.key}',
                                      ),
                                      onPressed: () {
                                        ctrl.markButtonTapped(
                                          'settings_insert_operator_chip_${chip.key}',
                                          exclusiveGroup:
                                              'settings_operator_chips',
                                        );
                                        _insertOperatorSnippet(chip.value);
                                      },
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 8),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                'Matching sections: ${visibleSections.length}',
                                key: const Key('settings_results_count_text'),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),

                    if (visibleSections.isEmpty)
                      _SettingsSectionCard(
                        cardKey: const Key('settings_empty_results_card'),
                        child: Text(
                          'No Settings sections match "$_settingsQuery". '
                          'Clear or broaden your Boolean search operators.',
                          key: const Key('settings_empty_results_text'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),

                    // 2. Strictly Alphabetically Sorted Diemleaf Settings Sections (A -> Z)
                    for (final section in visibleSections) ...[
                      _NestedSettingsMenuButton(
                        buttonKey: Key('settings_section_button_${section.id}'),
                        title: section.title,
                        expanded:
                            _expandedSections.contains(section.id) ||
                            singleMatchAutoExpand,
                        onTap: () =>
                            _toggleSetEntry(_expandedSections, section.id),
                      ),
                      if (_expandedSections.contains(section.id) ||
                          singleMatchAutoExpand) ...[
                        const SizedBox(height: 8),
                        _buildExpandedSectionBody(
                          context: context,
                          theme: theme,
                          colorScheme: colorScheme,
                          ctrl: ctrl,
                          isRinging: isRinging,
                          section: section,
                          trimmedQuery: trimmedQuery,
                        ),
                      ],
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
          ),
        );
      },
    );
  }

  Widget _buildExpandedSectionBody({
    required BuildContext context,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required PresetMessageController ctrl,
    required bool isRinging,
    required RousegridSettingsSectionEntry section,
    required String trimmedQuery,
  }) {
    final isLight = theme.brightness == Brightness.light;
    switch (section.kind) {
      case RousegridSettingsSectionKind.about:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Rousegrid — Multilingual Wake-Up Spoken Action Reminder Alarm',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              _buildBodyText(
                theme,
                'Version: 1.0.0\n'
                'Package: com.crispvanelabs.rousegrid\n'
                'Target Platforms: Android 16/17, iOS, iPadOS & macOS\n'
                'Storage Engine: Single-Instance Markdown '
                '(${PresetMarkdownCodec.canonicalFileName}) + '
                'Hardware Keychain / Android Keystore\n'
                'Offline Default: 100% Offline Local-First\n'
                'Documentation: ${RousegridSettingsCatalog.docsUrl}',
              ),
              const SizedBox(height: 8),
              Text(
                'Built to cut through post-wake sleep inertia ("morning brain '
                'fog") with an alternating 2×2 non-verbal alarm chime, '
                '2-second silence pause, and language-personalized female '
                'spoken reminder loop.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );

      case RousegridSettingsSectionKind.alarmAndNotificationHealth:
        final permHealthy = !ctrl.osSchedulePermissionDenied;
        final dndActive = ctrl.focusDndStatus.isActive;
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                permHealthy
                    ? 'Notifications & Exact Wake-Up Alarms: Ready'
                    : 'Notifications & Exact Wake-Up Alarms: Permission required in System Settings',
                key: const Key('settings_alarm_permission_health_text'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              _buildBodyText(
                theme,
                'Scheduled Wake-Up Alarm: '
                '${ctrl.dailySchedule.isEnabled ? 'Armed for ${ctrl.dailySchedule.combinedTimeLabel}' : 'Off (${ctrl.dailySchedule.combinedTimeLabel})'}\n'
                'Alarm Output Mode: ${ctrl.alarmOutputMode.title}\n'
                'Synced Phone Volume: ${ctrl.deviceVolumePercent}%\n'
                'Focus / Do Not Disturb Limit: '
                '${dndActive ? '${ctrl.focusDndStatus.modeLabel} is ON — alarm sound, vibration, and notification pop-up suppressed' : 'Inactive — scheduled alarms will ring normally'}',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('settings_open_alarm_permissions_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: ctrl.isButtonTapped(
                          'settings_open_alarm_permissions_button',
                        ),
                      ),
                      onPressed: isRinging
                          ? null
                          : () {
                              ctrl.markButtonTapped(
                                'settings_open_alarm_permissions_button',
                              );
                              ctrl.openOsAlarmPermissionSettings();
                            },
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Open Alarm Permission Settings'),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('settings_refresh_alarm_health_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: ctrl.isButtonTapped(
                          'settings_refresh_alarm_health_button',
                        ),
                      ),
                      onPressed: () async {
                        ctrl.markButtonTapped(
                          'settings_refresh_alarm_health_button',
                        );
                        await ctrl.refreshDeviceVolumeLevel();
                        await ctrl.refreshFocusOrDndStatus();
                        await ctrl.refreshArmedSchedulePermissionStatus();
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Refresh'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

      case RousegridSettingsSectionKind.howTo:
        final allGuides = RousegridSettingsCatalog.alphabeticalHowToGuides;
        final matchedGuides = trimmedQuery.isEmpty
            ? allGuides
            : BooleanQueryEngine.filter(
                records: allGuides,
                query: trimmedQuery,
              );
        final guidesToShow = matchedGuides.isEmpty ? allGuides : matchedGuides;
        final autoExpandGuide =
            trimmedQuery.isNotEmpty && matchedGuides.length == 1;
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < guidesToShow.length; i++) ...[
                _NestedSettingsMenuButton(
                  buttonKey: Key('howto_guide_button_${guidesToShow[i].id}'),
                  title: guidesToShow[i].title,
                  expanded:
                      _expandedHowToGuides.contains(guidesToShow[i].id) ||
                      autoExpandGuide,
                  compact: true,
                  onTap: () => _toggleSetEntry(
                    _expandedHowToGuides,
                    guidesToShow[i].id,
                  ),
                ),
                if (_expandedHowToGuides.contains(guidesToShow[i].id) ||
                    autoExpandGuide) ...[
                  const SizedBox(height: 6),
                  Container(
                    key: Key('howto_guide_body_${guidesToShow[i].id}'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colorScheme.outlineVariant,
                        width: 1.0,
                      ),
                    ),
                    child: _buildBodyText(
                      theme,
                      guidesToShow[i].id == 'shortcut_keys_guide'
                          ? ctrl.shortcutBindings.formatAlphabeticalGuideText()
                          : guidesToShow[i].body,
                    ),
                  ),
                ],
                if (i < guidesToShow.length - 1) const SizedBox(height: 8),
              ],
            ],
          ),
        );

      case RousegridSettingsSectionKind.legalAndLicenses:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildBoldHeading(theme, 'Application License'),
              const SizedBox(height: 4),
              _buildBodyText(
                theme,
                'Rousegrid source code is licensed under the MIT License '
                '(Copyright 2026 CrispVane Labs / Rousegrid Contributors). '
                'Rousegrid brand names, wordmarks, and icons are reserved.',
              ),
              const SizedBox(height: 10),
              _buildBoldHeading(theme, 'Third-Party Open-Source Components'),
              const SizedBox(height: 4),
              _buildBodyText(
                theme,
                '• Flutter SDK & Material UI — BSD 3-Clause License\n'
                '• Cupertino Icons — MIT License\n'
                '• Android Framework & Apple Foundation / AVFoundation / '
                'UserNotifications SDKs\n'
                'Zero third-party analytics, crash-reporting, or advertising '
                'SDKs are included.',
              ),
              const SizedBox(height: 10),
              _buildBoldHeading(
                theme,
                'Trademarks & Statutory Consumer Guarantees',
              ),
              const SizedBox(height: 4),
              _buildBodyText(
                theme,
                'Nothing in these terms excludes, restricts, or modifies any '
                'non-excludable statutory consumer guarantee under the '
                'Australian Consumer Law (Competition and Consumer Act 2010). '
                'Rousegrid is an independent product and is not affiliated '
                'with or endorsed by Apple Inc., Google LLC, Microsoft '
                'Corporation, or Dropbox, Inc.\n'
                'Legal & Disclosures: ${RousegridSettingsCatalog.legalUrl}',
              ),
            ],
          ),
        );

      case RousegridSettingsSectionKind.lightOrDarkMode:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pure high-contrast Black & White monochrome palette with '
                'dynamic button outlines:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _ThemeModeSelectableChip(
                      chipKey: const Key('theme_mode_chip_system'),
                      label: 'Auto',
                      selected: ctrl.themeModeName == 'system',
                      onTap: () => ctrl.setThemeModeName('system'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ThemeModeSelectableChip(
                      chipKey: const Key('theme_mode_chip_dark'),
                      label: 'Dark',
                      selected: ctrl.themeModeName == 'dark',
                      onTap: () => ctrl.setThemeModeName('dark'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ThemeModeSelectableChip(
                      chipKey: const Key('theme_mode_chip_light'),
                      label: 'Light',
                      selected: ctrl.themeModeName == 'light',
                      onTap: () => ctrl.setThemeModeName('light'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

      case RousegridSettingsSectionKind.markdownNotesFolderAndLiveSync:
        final sync = ctrl.markdownSyncStatus;
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Folder: ${sync.activeFolderLabel}',
                key: const Key('settings_markdown_folder_text'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              _buildBodyText(
                theme,
                'Single-instance file: ${PresetMarkdownCodec.canonicalFileName} '
                '(${ctrl.savedMessages.length} '
                '${ctrl.savedMessages.length == 1 ? 'message' : 'messages'})\n'
                'Bidirectional live sync active (${sync.pollIntervalMs} ms / '
                '< 1s polling) — saves to your default device Documents folder '
                'or a chosen Google Drive, OneDrive, Dropbox, or iCloud Drive '
                'folder without creating duplicate files.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('settings_markdown_choose_folder_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: ctrl.isButtonTapped(
                          'settings_markdown_choose_folder_button',
                        ),
                      ),
                      onPressed: isRinging
                          ? null
                          : () {
                              ctrl.markButtonTapped(
                                'settings_markdown_choose_folder_button',
                              );
                              ctrl.chooseMarkdownSyncFolder();
                            },
                      icon: const Icon(Icons.drive_folder_upload_outlined),
                      label: const Text('Choose Folder'),
                    ),
                  ),
                  if (sync.isCustomFolder)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: OutlinedButton.icon(
                        key: const Key('settings_markdown_reset_folder_button'),
                        style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                          isLight: isLight,
                          isTapped: ctrl.isButtonTapped(
                            'settings_markdown_reset_folder_button',
                          ),
                        ),
                        onPressed: isRinging
                            ? null
                            : () {
                                ctrl.markButtonTapped(
                                  'settings_markdown_reset_folder_button',
                                );
                                ctrl.resetMarkdownSyncFolderToDefault();
                              },
                        icon: const Icon(Icons.restore_outlined),
                        label: const Text('Reset to Local Default'),
                      ),
                    ),
                  Semantics(
                    button: true,
                    selected: ctrl.isMarkdownSyncNowTapped,
                    label: 'Sync Now',
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: OutlinedButton.icon(
                        key: const Key('settings_markdown_sync_now_button'),
                        style:
                            RousegridMonochromeTheme.markdownSyncNowButtonStyle(
                              isLight: theme.brightness == Brightness.light,
                              isTappedActive: ctrl.isMarkdownSyncNowTapped,
                            ),
                        onPressed: isRinging
                            ? null
                            : () {
                                ctrl.syncMarkdownPresetNow(
                                  triggeredByUserTap: true,
                                );
                              },
                        icon: const Icon(Icons.sync),
                        label: const Text('Sync Now'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

      case RousegridSettingsSectionKind.maxAlertTimeLimit:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_outlined, color: colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Max Alert Time Limit: '
                        '${AlertTimeLimitModel.summaryLabel(ctrl.maxAlertMinutes)}',
                        key: const Key('configured_time_limit_label'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _buildBodyText(
                theme,
                'Automatically stops the audio alert after this time limit '
                '(1–180 mins, default 30 mins) if not stopped manually.',
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: OutlinedButton.icon(
                  key: const Key('open_number_pad_button'),
                  style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                    isLight: isLight,
                    isTapped: ctrl.isButtonTapped('open_number_pad_button'),
                  ),
                  onPressed: isRinging
                      ? null
                      : () async {
                          ctrl.markButtonTapped('open_number_pad_button');
                          final chosen =
                              await showMaxTimeLimitNumberPadDialog(
                                context: context,
                                initialMinutes: ctrl.maxAlertMinutes,
                              );
                          if (chosen != null) {
                            await ctrl.setMaxAlertMinutes(chosen);
                          }
                        },
                  icon: const Icon(Icons.dialpad),
                  label: const Text('Set Max Time Limit (Number Pad)'),
                ),
              ),
            ],
          ),
        );

      case RousegridSettingsSectionKind.offlineDataPortability:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBodyText(
                theme,
                'Export your local Preset Spoken Reminder Messages, wake-up '
                'calendar schedule, max alert time limit, and alarm output '
                'mode to a portable UTF-8 JSON backup file, or import a '
                'Rousegrid JSON backup / Markdown reminder file offline '
                '(strict 2 MB cap; zero API keys or PII included).',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('settings_export_backup_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: ctrl.isButtonTapped(
                          'settings_export_backup_button',
                        ),
                      ),
                      onPressed: isRinging
                          ? null
                          : () async {
                              ctrl.markButtonTapped(
                                'settings_export_backup_button',
                                exclusiveGroup: 'portability_buttons',
                              );
                              final msg = await ctrl.exportOfflineBackup();
                              if (msg != null && mounted) {
                                setState(() {
                                  _portabilityStatusMessage = msg;
                                });
                              }
                            },
                      icon: const Icon(Icons.upload_file_outlined),
                      label: const Text('Export Backup'),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('settings_import_backup_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: ctrl.isButtonTapped(
                          'settings_import_backup_button',
                        ),
                      ),
                      onPressed: isRinging
                          ? null
                          : () async {
                              ctrl.markButtonTapped(
                                'settings_import_backup_button',
                                exclusiveGroup: 'portability_buttons',
                              );
                              final msg = await ctrl.importOfflineBackup();
                              if (msg != null && mounted) {
                                setState(() {
                                  _portabilityStatusMessage = msg;
                                });
                              }
                            },
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Import Backup'),
                    ),
                  ),
                ],
              ),
              if (_portabilityStatusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _portabilityStatusMessage!,
                  key: const Key('settings_portability_status_text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        );

      case RousegridSettingsSectionKind.optionalStudioNeuralVoicePreCache:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBodyText(
                theme,
                '100% offline by default. Enable only if you wish to pre-cache '
                'custom text with your own free-tier Gemini TTS API key.',
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('cloud_neural_consent_switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Explicit Consent for Neural Voice Pre-Synthesis',
                ),
                subtitle: const Text(
                  'AI disclosure: When enabled, custom reminder text you '
                  'save is sent directly to Google Gemini TTS using your '
                  'key to cache a local 24 kHz Kore female WAV file for '
                  'offline alarm playback.',
                ),
                value: ctrl.cloudNeuralOptIn,
                onChanged: isRinging
                    ? null
                    : (enabled) {
                        if (!enabled) {
                          RousegridKeyboardDismiss.hide(context);
                        }
                        ctrl.setCloudNeuralOptIn(enabled);
                      },
              ),
              if (ctrl.cloudNeuralOptIn) ...[
                const SizedBox(height: 8),
                TextField(
                  key: const Key('user_api_key_textfield'),
                  controller: _apiKeyTextController,
                  enabled: !isRinging,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onTapOutside: RousegridKeyboardDismiss.onTextFieldTapOutside,
                  onEditingComplete: () =>
                      RousegridKeyboardDismiss.hide(context),
                  onChanged: ctrl.updateUserApiKeyDebounced,
                  decoration: const InputDecoration(
                    labelText:
                        'Your Gemini Free-Tier API Key (stored in device Keychain/Keystore)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: const Key('clear_cached_audio_inline_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: ctrl.isButtonTapped(
                        'clear_cached_audio_inline_button',
                      ),
                    ),
                    onPressed: isRinging
                        ? null
                        : () {
                            ctrl.markButtonTapped(
                              'clear_cached_audio_inline_button',
                            );
                            widget.onRequestClearLocalData(context);
                          },
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: const Text('Clear Cached Audio & Reset Local Data'),
                  ),
                ),
              ),
            ],
          ),
        );

      case RousegridSettingsSectionKind.privacyAndSecurity:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: _buildBodyText(
            theme,
            '1. Local-First Zero-PII Architecture: All wake-up spoken '
            'reminders, schedules, and Boolean searches execute locally on '
            'your device with zero user accounts, zero analytics, and zero '
            'advertising trackers.\n\n'
            '2. Hardware Keychain & Android Keystore Isolation: Optional '
            'user-supplied Gemini TTS API keys are encrypted inside Apple '
            'Keychain or Android Keystore AES-256-GCM and are never included '
            'in Markdown files or exported JSON backups.\n\n'
            '3. OWASP MASVS v2.1 Hardening: Non-exported alarm broadcast '
            'receivers, Direct Boot resilience, 2,048-byte Boolean parser '
            'caps, 280-character message bounds, and a 2 MB import ceiling.\n\n'
            '4. Synthetic Voice Transparency (APP 1.7–1.9 & EU AI Act '
            'Art. 50): Bundled Kore voices and on-device female TTS run 100% '
            'offline; custom text is sent for neural pre-caching only when '
            'you explicitly toggle opt-in consent ON.\n\n'
            'Privacy Policy: ${RousegridSettingsCatalog.privacyUrl}',
          ),
        );

      case RousegridSettingsSectionKind.regionTimeZoneAndDaylightSavingSync:
        final tz = ctrl.deviceTimeZoneInfo;
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Device Clock Zone: ${tz.diemleafZoneDescription}',
                key: const Key('settings_timezone_zone_text'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Status: ${tz.dstStatusLabel}',
                key: const Key('settings_timezone_dst_status_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              _buildBodyText(
                theme,
                'Rousegrid monitors OS time-zone, clock, and Daylight Saving '
                'Time broadcasts automatically so your daily wake-up alarm '
                'always rings at your intended local wall-clock time.',
              ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: const Key('settings_sync_timezone_now_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: ctrl.isButtonTapped(
                        'settings_sync_timezone_now_button',
                      ),
                    ),
                    onPressed: () {
                      ctrl.markButtonTapped(
                        'settings_sync_timezone_now_button',
                      );
                      ctrl.syncRegionTimeZoneAndDstNow();
                    },
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Sync Now'),
                  ),
                ),
              ),
            ],
          ),
        );

      case RousegridSettingsSectionKind.reportAConcern:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: _buildBodyText(
            theme,
            'Rousegrid operates 100% offline by default and never transmits '
            'crash reports, usage telemetry, or spoken reminder text.\n\n'
            '• Usability & WCAG 2.2 AA Accessibility Feedback: Share your '
            'platform, OS version, and reproduction steps (without attaching '
            'personal reminder files) via our official support portal.\n'
            '• Coordinated Security Disclosure: Report suspected security '
            'vulnerabilities privately under our EU Cyber Resilience Act '
            'Art. 14 24h/72h acknowledgement workflow.\n\n'
            'Official Support & Security Contact: '
            '${RousegridSettingsCatalog.supportUrl}',
          ),
        );

      case RousegridSettingsSectionKind.searchOperatorAndCommandReference:
        final allCats =
            RousegridSettingsCatalog.alphabeticalOperatorCategories;
        final matchedCats = trimmedQuery.isEmpty
            ? allCats
            : BooleanQueryEngine.filter(
                records: allCats,
                query: trimmedQuery,
              );
        final catsToShow = matchedCats.isEmpty ? allCats : matchedCats;
        final autoExpandCat =
            trimmedQuery.isNotEmpty && matchedCats.length == 1;
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBodyText(
                theme,
                'Evaluated locally in volatile RAM (zero search history '
                'persisted). Precedence: ( ) -> - / NOT -> AROUND(N) -> AND '
                '-> OR / |.',
              ),
              const SizedBox(height: 10),
              for (int i = 0; i < catsToShow.length; i++) ...[
                _NestedSettingsMenuButton(
                  buttonKey: Key('operator_category_button_${catsToShow[i].id}'),
                  title: catsToShow[i].title,
                  expanded:
                      _expandedOperatorCategories.contains(catsToShow[i].id) ||
                      autoExpandCat,
                  compact: true,
                  onTap: () => _toggleSetEntry(
                    _expandedOperatorCategories,
                    catsToShow[i].id,
                  ),
                ),
                if (_expandedOperatorCategories.contains(catsToShow[i].id) ||
                    autoExpandCat) ...[
                  const SizedBox(height: 6),
                  Container(
                    key: Key('operator_category_body_${catsToShow[i].id}'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colorScheme.outlineVariant,
                        width: 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (int r = 0;
                            r < catsToShow[i].rows.length;
                            r++) ...[
                          Text(
                            catsToShow[i].rows[r].syntax,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            catsToShow[i].rows[r].behavior,
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Example: ${catsToShow[i].rows[r].example}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (r < catsToShow[i].rows.length - 1)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Divider(height: 1),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (i < catsToShow.length - 1) const SizedBox(height: 8),
              ],
            ],
          ),
        );

      case RousegridSettingsSectionKind.shortcutKeys:
        final bindings = ctrl.shortcutBindings;
        final actions = RousegridShortcutAction.alphabetical;
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBodyText(
                theme,
                'Vanilla default: no shortcut keys are assigned on first '
                'startup. Tap Assign or Change next to any element below '
                '(listed alphabetically) to configure your own keyboard '
                'shortcut keys.',
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${bindings.assignedCount} / ${actions.length} assigned',
                      key: const Key('settings_shortcut_assigned_count_text'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      key: const Key('settings_reset_all_shortcuts_button'),
                      style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                        isLight: isLight,
                        isTapped: ctrl.isButtonTapped(
                          'settings_reset_all_shortcuts_button',
                        ),
                      ),
                      onPressed: isRinging || bindings.isEmpty
                          ? null
                          : () async {
                              ctrl.markButtonTapped(
                                'settings_reset_all_shortcuts_button',
                              );
                              await ctrl.resetAllShortcutBindings();
                              if (mounted) {
                                setState(() {
                                  _shortcutStatusMessage =
                                      'Reset all shortcut keys to Unassigned.';
                                });
                              }
                            },
                      icon: const Icon(Icons.restart_alt, size: 18),
                      label: const Text('Reset All'),
                    ),
                  ),
                ],
              ),
              if (_shortcutStatusMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _shortcutStatusMessage!,
                  key: const Key('settings_shortcut_status_text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              for (int i = 0; i < actions.length; i++) ...[
                Builder(
                  builder: (rowContext) {
                    final action = actions[i];
                    final assigned = bindings.bindingFor(action);
                    final assignBtnId = 'shortcut_assign_button_${action.id}';
                    final clearBtnId = 'shortcut_clear_button_${action.id}';
                    return Padding(
                      key: Key('settings_shortcut_row_${action.id}'),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Text(
                                  action.label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                key: Key('shortcut_badge_${action.id}'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: assigned != null
                                      ? colorScheme.onSurface
                                      : colorScheme.surface,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: colorScheme.outline,
                                    width: 1.0,
                                  ),
                                ),
                                child: Text(
                                  assigned?.displayLabel ?? 'Unassigned',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: assigned != null
                                        ? colorScheme.surface
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                child: OutlinedButton(
                                  key: Key(assignBtnId),
                                  style:
                                      RousegridMonochromeTheme.tappedAwareButtonStyle(
                                        isLight: isLight,
                                        isTapped: ctrl.isButtonTapped(
                                          assignBtnId,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                      ),
                                  onPressed: isRinging
                                      ? null
                                      : () async {
                                          ctrl.markButtonTapped(assignBtnId);
                                          RousegridKeyboardDismiss.hide(
                                            context,
                                          );
                                          final result =
                                              await showShortcutKeyCaptureDialog(
                                                context: context,
                                                action: action,
                                                allBindings:
                                                    ctrl.shortcutBindings,
                                              );
                                          if (result == null || !mounted) {
                                            return;
                                          }
                                          if (result.cleared) {
                                            await ctrl.clearShortcutBinding(
                                              action,
                                            );
                                            if (mounted) {
                                              setState(() {
                                                _shortcutStatusMessage =
                                                    'Cleared shortcut for "${action.label}".';
                                              });
                                            }
                                          } else if (result.binding != null) {
                                            final conflict = await ctrl
                                                .setShortcutBinding(
                                                  action,
                                                  result.binding!,
                                                );
                                            if (mounted) {
                                              setState(() {
                                                _shortcutStatusMessage =
                                                    conflict != null
                                                    ? 'Assigned ${result.binding!.displayLabel} to "${action.label}" (reassigned from "${conflict.label}").'
                                                    : 'Assigned ${result.binding!.displayLabel} to "${action.label}".';
                                              });
                                            }
                                          }
                                        },
                                  child: Text(
                                    assigned == null ? 'Assign' : 'Change',
                                  ),
                                ),
                              ),
                              if (assigned != null)
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: OutlinedButton(
                                    key: Key(clearBtnId),
                                    style:
                                        RousegridMonochromeTheme.tappedAwareButtonStyle(
                                          isLight: isLight,
                                          isTapped: ctrl.isButtonTapped(
                                            clearBtnId,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                        ),
                                    onPressed: isRinging
                                        ? null
                                        : () async {
                                            ctrl.markButtonTapped(clearBtnId);
                                            await ctrl.clearShortcutBinding(
                                              action,
                                            );
                                            if (mounted) {
                                              setState(() {
                                                _shortcutStatusMessage =
                                                    'Cleared shortcut for "${action.label}".';
                                              });
                                            }
                                          },
                                    child: const Text('Clear'),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                if (i < actions.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        );

      case RousegridSettingsSectionKind.zeroPiiLocalFirstPrivacy:
        return _SettingsSectionCard(
          cardKey: Key('settings_section_card_${section.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBodyText(
                theme,
                'Your preset spoken reminder messages, wake-up calendar '
                'schedules, Markdown notes, and Boolean search queries stay '
                '100% local on your device or inside the folder you explicitly '
                'choose. Zero analytics, zero ad SDKs, and zero personal '
                'identifiers are collected.',
              ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    key: const Key('settings_clear_local_data_button'),
                    style: RousegridMonochromeTheme.tappedAwareButtonStyle(
                      isLight: isLight,
                      isTapped: ctrl.isButtonTapped(
                        'settings_clear_local_data_button',
                      ),
                    ),
                    onPressed: isRinging
                        ? null
                        : () {
                            ctrl.markButtonTapped(
                              'settings_clear_local_data_button',
                            );
                            widget.onRequestClearLocalData(context);
                          },
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: const Text(
                      'Clear Cached Audio & Reset Local Data',
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _buildBoldHeading(ThemeData theme, String text) {
    return Semantics(
      header: true,
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildBodyText(ThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
    );
  }
}

/// Diemleaf-style crisp Black & White selectable nested Settings accordion button.
class _NestedSettingsMenuButton extends StatelessWidget {
  const _NestedSettingsMenuButton({
    required this.buttonKey,
    required this.title,
    required this.expanded,
    required this.onTap,
    this.compact = false,
  });

  final Key buttonKey;
  final String title;
  final bool expanded;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bgColor = expanded ? colorScheme.onSurface : colorScheme.surface;
    final fgColor = expanded ? colorScheme.surface : colorScheme.onSurface;
    final borderColor = expanded
        ? colorScheme.onSurface
        : colorScheme.outline;

    return Semantics(
      button: true,
      toggled: expanded,
      label: title,
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: borderColor,
            width: expanded ? 1.5 : 1.0,
          ),
        ),
        child: InkWell(
          key: buttonKey,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: compact ? 48 : 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      expanded ? '✓ $title' : title,
                      style:
                          (compact
                                  ? theme.textTheme.bodyMedium
                                  : theme.textTheme.titleSmall)
                              ?.copyWith(
                                color: fgColor,
                                fontWeight: expanded
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: fgColor,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.cardKey,
    required this.child,
  });

  final Key cardKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      key: cardKey,
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.outline, width: 1.0),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: child,
      ),
    );
  }
}

/// Diemleaf pure Black & White selectable chip (`Auto`, `Dark`, `Light`)
/// inside `'Light or Dark mode'`.
class _ThemeModeSelectableChip extends StatelessWidget {
  const _ThemeModeSelectableChip({
    required this.chipKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key chipKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bgColor = selected ? colorScheme.onSurface : colorScheme.surface;
    final fgColor = selected ? colorScheme.surface : colorScheme.onSurface;

    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '$label theme mode',
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected ? colorScheme.onSurface : colorScheme.outline,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: InkWell(
          key: chipKey,
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Text(
                  selected ? '✓ $label' : label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: fgColor,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
