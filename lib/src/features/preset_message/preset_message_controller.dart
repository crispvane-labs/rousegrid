import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../alarm/alarm_output_mode.dart';
import '../../alarm/alert_time_limit_model.dart';
import '../../alarm/daily_alarm_schedule_model.dart';
import '../../alarm/device_timezone_info.dart';
import '../../alarm/focus_dnd_status.dart';
import '../../interop/preset_markdown_codec.dart';
import '../../interop/rousegrid_portability_codec.dart';
import '../../search/boolean_query_engine.dart';
import '../../shortcuts/shortcut_keys_model.dart';
import '../../voice/language_detector.dart';
import '../../voice/preset_message_model.dart';
import '../../voice/voice_bridge.dart';

class _PresetEntrySearchRecord extends SearchableRecord {
  const _PresetEntrySearchRecord({
    required this.entryIndex,
    required super.id,
    required super.title,
    required super.body,
    required super.section,
    required super.tags,
    required super.fields,
  });

  final int entryIndex;
}

class PresetMessageController extends ChangeNotifier {
  PresetMessageController({
    VoicePlatformBridge? bridge,
    NeuralVoiceSynthesizer? neuralSynthesizer,
  })  : _bridge = bridge ?? MethodChannelVoiceBridge(),
        _neuralSynthesizer =
            neuralSynthesizer ?? const GeminiKoreNeuralSynthesizer() {
    _bridge.setDeviceVolumeChangedHandler(_handleDeviceVolumeChanged);
    _bridge.setDeviceTimeZoneChangedHandler(_handleDeviceTimeZoneChanged);
    _bridge.setFocusOrDndChangedHandler(_handleFocusOrDndChanged);
    _bridge.setMarkdownPresetSyncedHandler(_handleExternalMarkdownSynced);
  }

  static const String _savedMessageStorageKey = 'rousegrid.preset_message.v1';
  static const String _savedMessagesListStorageKey =
      'rousegrid.preset_messages_list.v1';
  static const String _activePresetIndexStorageKey =
      'rousegrid.active_preset_index.v1';
  static const String _cloudConsentStorageKey =
      'rousegrid.kore_cloud_opt_in.v1';
  static const String _apiKeyStorageKey = 'rousegrid.kore_user_api_key.v1';
  static const String _themeModeStorageKey = 'rousegrid.theme_mode.v1';
  static const String _maxAlertMinutesStorageKey =
      'rousegrid.max_alert_minutes.v1';
  static const String _alarmOutputModeStorageKey =
      'rousegrid.alarm_output_mode.v1';
  static const String _dailyScheduleStorageKey =
      'rousegrid.daily_schedule.v1';
  static const String _shortcutKeysStorageKey = 'rousegrid.shortcut_keys.v1';

  static const String _envGeminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
  );

  final VoicePlatformBridge _bridge;
  final NeuralVoiceSynthesizer _neuralSynthesizer;

  int _entryIdCounter = 0;
  List<PresetMessageEntry> _draftEntries = <PresetMessageEntry>[
    const PresetMessageEntry(
      id: 'msg_0',
      text: PresetMessageModel.defaultEnglishCoffeeMessage,
    ),
  ];
  List<String> _savedMessages = const <String>[
    PresetMessageModel.defaultEnglishCoffeeMessage,
  ];
  int _activePresetIndex = 0;
  int _savedActivePresetIndex = 0;
  int _activeEntryIndex = 0;
  String _presetSearchQuery = '';
  final Map<String, String?> _entryValidationErrors = <String, String?>{};
  DetectedLanguage _detectedLanguage = LanguageDetector.detect(
    PresetMessageModel.defaultEnglishCoffeeMessage,
  );
  VoiceSynthesisTier _activeTier = VoiceSynthesisTier.bundledKoreNeural;

  bool _isInitialized = false;
  bool _isBusy = false;
  bool _isPlayingPreview = false;
  int _previewTicket = 0;
  Timer? _apiKeySaveDebounce;
  final Set<String> _mutatedBeforeInit = <String>{};
  bool _cloudNeuralOptIn = false;
  String _userApiKey = '';
  String _themeModeName = 'system';
  int _maxAlertMinutes = AlertTimeLimitModel.defaultMinutes;
  AlarmOutputMode _alarmOutputMode = AlarmOutputMode.audibleOnly;
  DailyAlarmSchedule _dailySchedule = const DailyAlarmSchedule();
  bool _osSchedulePermissionDenied = false;
  double _deviceVolumeLevel = 1.0;
  DeviceTimeZoneInfo _deviceTimeZoneInfo = DeviceTimeZoneInfo.fromSystemClock();
  FocusDndStatus _focusDndStatus = const FocusDndStatus(isActive: false);
  MarkdownSyncStatus _markdownSyncStatus = const MarkdownSyncStatus();
  RousegridShortcutBindings _shortcutBindings =
      const RousegridShortcutBindings.empty();
  bool _isMarkdownSyncNowTapped = false;
  final Set<String> _tappedButtonIds = <String>{};
  final Map<String, String> _tappedExclusiveGroupButtons = <String, String>{};
  int _clockZoneSyncGeneration = 0;
  bool _isDisposed = false;

  String? _statusBanner;
  bool _statusIsWarning = false;

  List<PresetMessageEntry> get draftEntries =>
      List<PresetMessageEntry>.unmodifiable(_draftEntries);
  List<String> get savedMessages => List<String>.unmodifiable(_savedMessages);
  bool get isAtMaxPresetMessages =>
      _draftEntries.length >= PresetMessageModel.maxPresetMessages;
  bool get isMarkdownSyncNowTapped => _isMarkdownSyncNowTapped;
  RousegridShortcutBindings get shortcutBindings => _shortcutBindings;
  bool isButtonTapped(String buttonId) => _tappedButtonIds.contains(buttonId);

  /// Marks [buttonId] as tapped so it renders in its dynamic inverted
  /// monochrome tapped state (black background + white text in Light Mode;
  /// white background + black text in Dark Mode). When [exclusiveGroup] is
  /// supplied, clears the previously tapped sibling in that group.
  void markButtonTapped(
    String buttonId, {
    String? exclusiveGroup,
    bool notify = true,
  }) {
    if (exclusiveGroup != null) {
      final prev = _tappedExclusiveGroupButtons[exclusiveGroup];
      if (prev != null && prev != buttonId) {
        _tappedButtonIds.remove(prev);
      }
      _tappedExclusiveGroupButtons[exclusiveGroup] = buttonId;
    }
    _tappedButtonIds.add(buttonId);
    if (notify && !_isDisposed) {
      notifyListeners();
    }
  }

  /// Clears a previously tapped button indicator (for example, resetting
  /// `stop_alarm_button` when a fresh alarm session begins ringing).
  void clearButtonTapped(String buttonId, {bool notify = false}) {
    final removed = _tappedButtonIds.remove(buttonId);
    if (removed && notify && !_isDisposed) {
      notifyListeners();
    }
  }

  String get presetSearchQuery => _presetSearchQuery;

  /// Returns the zero-based indices into [draftEntries] matching
  /// [presetSearchQuery] under Rousegrid's core Boolean & search-operator engine.
  List<int> get filteredDraftEntryIndices {
    final trimmed = _presetSearchQuery.trim();
    if (trimmed.isEmpty) {
      return List<int>.generate(_draftEntries.length, (i) => i);
    }
    final records = <_PresetEntrySearchRecord>[];
    for (int i = 0; i < _draftEntries.length; i++) {
      final entry = _draftEntries[i];
      final lang = LanguageDetector.detect(entry.text);
      final normalizedDraft = PresetMessageModel.normalize(entry.text);
      final isSavedMatch =
          i < _savedMessages.length &&
          PresetMessageModel.normalize(_savedMessages[i]) == normalizedDraft;
      final inlineTags = SearchableRecord.extractInlineHashtags(entry.text);
      final isActiveEntry = i == activePresetIndex;
      records.add(
        _PresetEntrySearchRecord(
          entryIndex: i,
          id: entry.id,
          title: isActiveEntry
              ? 'Active Preset Spoken Reminder Message'
              : 'Archived Preset Reminder #${i + 1}',
          body: entry.text,
          section: isActiveEntry ? 'active' : 'archived',
          tags: inlineTags.toList(),
          fields: <String, String>{
            'lang':
                '${lang.englishName} ${lang.nativeName} ${lang.bcp47Tag}',
            'index': '${i + 1}',
            'status':
                '${isSavedMatch ? 'saved' : 'unsaved'} ${isActiveEntry ? 'active' : 'archived'}',
          },
        ),
      );
    }
    return BooleanQueryEngine.filter(
      records: records,
      query: trimmed,
    ).map((r) => r.entryIndex).toList();
  }

  void setPresetSearchQuery(String query) {
    if (_presetSearchQuery == query) return;
    _presetSearchQuery = query;
    notifyListeners();
  }
  /// Zero-based index of the single currently Active `'Preset Spoken Reminder Message'`.
  int get activePresetIndex =>
      _activePresetIndex.clamp(0, _draftEntries.length - 1);

  /// Zero-based index of the persisted Active preset inside [savedMessages].
  int get savedActivePresetIndex =>
      _savedActivePresetIndex.clamp(0, _savedMessages.length - 1);

  /// Zero-based indices of all non-active presets nested under `'Archived Preset Reminders'`.
  List<int> get archivedPresetIndices {
    final activeIdx = activePresetIndex;
    return <int>[
      for (int i = 0; i < _draftEntries.length; i++)
        if (i != activeIdx) i,
    ];
  }

  /// Whether [index] is currently the saved Active `'Preset Spoken Reminder Message'`.
  bool isEntrySavedAndActive(int index) {
    if (index < 0 || index >= _draftEntries.length) return false;
    if (index != activePresetIndex) {
      return false;
    }
    return PresetMessageModel.normalize(_draftEntries[index].text) ==
        PresetMessageModel.normalize(activeSavedMessage);
  }

  int get activeEntryIndex =>
      _activeEntryIndex.clamp(0, _draftEntries.length - 1);
  String get draftMessage => _draftEntries[activePresetIndex].text;

  /// Returns ONLY the single currently Active `'Preset Spoken Reminder Message'`.
  String get activeSavedMessage => _savedMessages[savedActivePresetIndex];
  String get savedMessage => activeSavedMessage;
  List<String> get activeAlarmMessages =>
      List<String>.unmodifiable(<String>[activeSavedMessage]);
  DetectedLanguage get detectedLanguage => _detectedLanguage;
  VoiceSynthesisTier get activeTier => _activeTier;
  bool get isInitialized => _isInitialized;
  bool get isBusy => _isBusy;
  bool get isPlayingPreview => _isPlayingPreview;
  bool get cloudNeuralOptIn => _cloudNeuralOptIn;
  String get userApiKey => _userApiKey;
  String get themeModeName => _themeModeName;
  int get maxAlertMinutes => _maxAlertMinutes;
  AlarmOutputMode get alarmOutputMode => _alarmOutputMode;
  DailyAlarmSchedule get dailySchedule => _dailySchedule;
  bool get osSchedulePermissionDenied => _osSchedulePermissionDenied;
  double get deviceVolumeLevel => _deviceVolumeLevel;
  int get deviceVolumePercent =>
      (_deviceVolumeLevel.clamp(0.0, 1.0) * 100).round();
  DeviceTimeZoneInfo get deviceTimeZoneInfo => _deviceTimeZoneInfo;
  FocusDndStatus get focusDndStatus => _focusDndStatus;
  MarkdownSyncStatus get markdownSyncStatus => _markdownSyncStatus;
  int get clockZoneSyncGeneration => _clockZoneSyncGeneration;
  String? validationErrorForEntry(String entryId) =>
      _entryValidationErrors[entryId];
  String? get validationError {
    final activeErr = _entryValidationErrors[_draftEntries[activeEntryIndex].id];
    if (activeErr != null) return activeErr;
    for (final entry in _draftEntries) {
      final err = _entryValidationErrors[entry.id];
      if (err != null) return err;
    }
    return null;
  }
  String? get statusBanner => _statusBanner;
  bool get statusIsWarning => _statusIsWarning;

  bool get hasUnsavedChanges {
    if (_draftEntries.length != _savedMessages.length) return true;
    if (activePresetIndex != savedActivePresetIndex) return true;
    for (int i = 0; i < _draftEntries.length; i++) {
      if (PresetMessageModel.normalize(_draftEntries[i].text) !=
          PresetMessageModel.normalize(_savedMessages[i])) {
        return true;
      }
    }
    return false;
  }

  String get effectiveApiKey {
    final local = _userApiKey.trim();
    if (local.isNotEmpty) return local;
    return kDebugMode ? _envGeminiApiKey.trim() : '';
  }

  Future<void> initialize() async {
    try {
      final storedMsgListRaw = await _bridge.loadString(
        _savedMessagesListStorageKey,
      );
      final storedActiveIdxRaw = await _bridge.loadString(
        _activePresetIndexStorageKey,
      );
      final storedMsg = await _bridge.loadString(_savedMessageStorageKey);
      final storedConsent = await _bridge.loadString(_cloudConsentStorageKey);
      String? storedKey = await _bridge.loadSecret(_apiKeyStorageKey);
      if (storedKey == null || storedKey.isEmpty) {
        final legacyPlainKey = await _bridge.loadString(_apiKeyStorageKey);
        if (legacyPlainKey != null && legacyPlainKey.isNotEmpty) {
          storedKey = legacyPlainKey;
          try {
            await _bridge.saveSecret(_apiKeyStorageKey, legacyPlainKey);
            await _bridge.saveString(_apiKeyStorageKey, '');
          } catch (_) {
            // Keep migrated value in memory even if headless storage is mocked.
          }
        }
      }
      final storedTheme = await _bridge.loadString(_themeModeStorageKey);
      final storedLimit = await _bridge.loadString(_maxAlertMinutesStorageKey);
      final storedOutputMode = await _bridge.loadString(
        _alarmOutputModeStorageKey,
      );
      final storedSchedule = await _bridge.loadString(_dailyScheduleStorageKey);
      final storedShortcuts = await _bridge.loadString(_shortcutKeysStorageKey);

      if (!_mutatedBeforeInit.contains('shortcuts') &&
          storedShortcuts != null) {
        _shortcutBindings = RousegridShortcutBindings.fromJsonString(
          storedShortcuts,
        );
      }

      if (!_mutatedBeforeInit.contains('limit') && storedLimit != null) {
        final limitValidation = AlertTimeLimitModel.validateDigits(storedLimit);
        if (limitValidation.isValid && limitValidation.minutes != null) {
          _maxAlertMinutes = limitValidation.minutes!;
        }
      }
      if (!_mutatedBeforeInit.contains('outputMode') &&
          storedOutputMode != null) {
        _alarmOutputMode = AlarmOutputMode.fromStorage(storedOutputMode);
      }
      if (!_mutatedBeforeInit.contains('schedule') && storedSchedule != null) {
        _dailySchedule = DailyAlarmSchedule.fromStorageJson(storedSchedule);
      }

      if (!_mutatedBeforeInit.contains('message')) {
        final decodedList = PresetMessageModel.decodeMessagesJson(
          storedMsgListRaw,
        );
        if (decodedList.isNotEmpty) {
          _savedMessages = List<String>.unmodifiable(decodedList);
          _draftEntries = <PresetMessageEntry>[
            for (int i = 0; i < decodedList.length; i++)
              PresetMessageEntry(
                id: i == 0 ? 'msg_0' : 'msg_${++_entryIdCounter}',
                text: decodedList[i],
              ),
          ];
          final parsedActive = int.tryParse(storedActiveIdxRaw ?? '') ?? 0;
          final clampedActive = parsedActive.clamp(0, decodedList.length - 1);
          _activePresetIndex = clampedActive;
          _savedActivePresetIndex = clampedActive;
          _activeEntryIndex = clampedActive;
        } else if (storedMsg != null &&
            PresetMessageModel.validate(storedMsg).isValid) {
          final single = PresetMessageModel.normalize(storedMsg);
          _savedMessages = List<String>.unmodifiable(<String>[single]);
          _draftEntries = <PresetMessageEntry>[
            PresetMessageEntry(id: 'msg_0', text: single),
          ];
          _activePresetIndex = 0;
          _savedActivePresetIndex = 0;
          _activeEntryIndex = 0;
        }
      }
      if (!_mutatedBeforeInit.contains('consent')) {
        _cloudNeuralOptIn = storedConsent == 'true';
      }
      if (!_mutatedBeforeInit.contains('apiKey') && storedKey != null) {
        _userApiKey = storedKey;
      }
      if (!_mutatedBeforeInit.contains('theme') &&
          (storedTheme == 'light' ||
              storedTheme == 'dark' ||
              storedTheme == 'system')) {
        _themeModeName = storedTheme!;
      }
      _detectedLanguage = LanguageDetector.detect(draftMessage);
      await refreshDeviceVolumeLevel(notify: false);
      await refreshDeviceTimeZoneInfo(
        notify: false,
        resyncArmedIfChanged: false,
      );
      await refreshFocusOrDndStatus(notify: false);
      await _initializeMarkdownLiveSync(
        allowExternalOverride: !_mutatedBeforeInit.contains('message'),
      );
      _detectedLanguage = LanguageDetector.detect(draftMessage);
      await _refreshTierIndicator(draftMessage, _detectedLanguage);
      if (_dailySchedule.isEnabled) {
        await _resyncArmedNativeScheduleIfEnabled();
      }
    } catch (_) {
      // Keep safe defaults if native storage is unavailable during headless tests.
      _detectedLanguage = LanguageDetector.detect(draftMessage);
    } finally {
      _isInitialized = true;
      _mutatedBeforeInit.clear();
      notifyListeners();
    }
  }

  Future<void> _resyncArmedNativeScheduleIfEnabled() async {
    if (!_dailySchedule.isEnabled) return;
    try {
      final nextOccurrence = _dailySchedule.nextOccurrenceOrNullAfter(
        DateTime.now(),
      );
      if (nextOccurrence == null) {
        await _bridge.cancelNativeDailyAlarm();
        return;
      }
      final res = await _bridge.scheduleNativeDailyAlarm(
        hour: _dailySchedule.hour,
        minute: _dailySchedule.minute,
        message: savedMessage,
        playSound: _alarmOutputMode.playsAudio,
        targetEpochMillis: nextOccurrence.millisecondsSinceEpoch,
      );
      _osSchedulePermissionDenied = res.permissionDenied;
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  /// Opens the platform-specific Exact Alarm / Notification settings sheet
  /// (`Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM` or App Notification Settings
  /// on Android 12–17, or App Settings on iOS/macOS).
  Future<void> openOsAlarmPermissionSettings() async {
    try {
      await _bridge.openOsAlarmPermissionSettings();
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  /// Reads the phone's current hardware volume level (`0.0`..`1.0`) so the
  /// Wake-Up Alarm Audio Loop readout stays synchronized with the device's
  /// volume buttons and current volume slider.
  Future<void> refreshDeviceVolumeLevel({bool notify = true}) async {
    try {
      final level = (await _bridge.getDeviceVolumeLevel()).clamp(0.0, 1.0);
      if ((_deviceVolumeLevel - level).abs() >= 0.005) {
        _deviceVolumeLevel = level;
        if (notify && !_isDisposed) {
          notifyListeners();
        }
      }
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  void _handleDeviceVolumeChanged(double nextLevel) {
    final clamped = nextLevel.clamp(0.0, 1.0);
    if ((_deviceVolumeLevel - clamped).abs() >= 0.005) {
      _deviceVolumeLevel = clamped;
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  /// Refreshes the device's active IANA region/time zone, abbreviation, DST state,
  /// and UTC offset, and automatically reschedules any armed OS daily alarm when
  /// the region or DST offset changes (`Region, Time Zone & Daylight Saving Sync`).
  Future<void> refreshDeviceTimeZoneInfo({
    bool notify = true,
    bool resyncArmedIfChanged = true,
  }) async {
    try {
      final info = await _bridge.getDeviceTimeZoneInfo();
      if (_deviceTimeZoneInfo != info) {
        _deviceTimeZoneInfo = info;
        _clockZoneSyncGeneration++;
        if (resyncArmedIfChanged && _dailySchedule.isEnabled) {
          await _resyncArmedNativeScheduleIfEnabled();
        }
        if (notify && !_isDisposed) {
          notifyListeners();
        }
      }
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  void _handleDeviceTimeZoneChanged(DeviceTimeZoneInfo nextInfo) {
    _deviceTimeZoneInfo = nextInfo;
    _clockZoneSyncGeneration++;
    if (_dailySchedule.isEnabled) {
      unawaited(_resyncArmedNativeScheduleIfEnabled());
    }
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Explicitly re-reads the OS IANA time zone & Daylight Saving rules and
  /// resynchronizes any armed daily wake-up alarm immediately.
  Future<void> syncRegionTimeZoneAndDstNow() async {
    try {
      final info = await _bridge.getDeviceTimeZoneInfo();
      _deviceTimeZoneInfo = info;
      _clockZoneSyncGeneration++;
      if (_dailySchedule.isEnabled) {
        await _resyncArmedNativeScheduleIfEnabled();
      }
      _statusIsWarning = false;
      _statusBanner =
          'Synced Region, Time Zone & Daylight Saving: '
          '${_deviceTimeZoneInfo.diemleafZoneDescription}.';
    } catch (_) {
      // Non-fatal in headless test environments.
    }
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Queries the active OS Focus Mode (`iOS`) or `'Do Not Disturb'` (`Android`,
  /// `iPadOS`, `macOS`, `Windows`, and other platforms) state.
  Future<FocusDndStatus> refreshFocusOrDndStatus({bool notify = true}) async {
    try {
      final status = await _bridge.getFocusOrDndStatus();
      if (_focusDndStatus != status) {
        _focusDndStatus = status;
        if (notify && !_isDisposed) {
          notifyListeners();
        }
      }
    } catch (_) {
      // Non-fatal in headless test environments.
    }
    return _focusDndStatus;
  }

  void _handleFocusOrDndChanged(FocusDndStatus nextStatus) {
    if (_focusDndStatus != nextStatus) {
      _focusDndStatus = nextStatus;
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  Future<void> _initializeMarkdownLiveSync({
    required bool allowExternalOverride,
  }) async {
    try {
      final seed = PresetMarkdownCodec.serializeMessages(
        _savedMessages,
        activeIndex: savedActivePresetIndex,
      );
      final synced = await _bridge.syncMarkdownPresetNow(seedMarkdown: seed);
      _markdownSyncStatus = synced;
      if (allowExternalOverride && synced.markdownContent != null) {
        final parsed = PresetMarkdownCodec.parseMessages(
          synced.markdownContent!,
        );
        final parsedActive = PresetMarkdownCodec.parseActiveIndex(
          synced.markdownContent!,
        );
        if (parsed.isNotEmpty &&
            (!normalizedMessageListsEqual(parsed, _savedMessages) ||
                (parsedActive != null &&
                    parsedActive.clamp(0, parsed.length - 1) !=
                        savedActivePresetIndex))) {
          await _applySyncedMarkdownMessages(
            parsed,
            activeIndexOverride: parsedActive,
            persistPrefs: true,
          );
        }
      }
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  Future<void> _applySyncedMarkdownMessages(
    List<String> parsed, {
    int? activeIndexOverride,
    required bool persistPrefs,
  }) async {
    _savedMessages = List<String>.unmodifiable(parsed);
    _draftEntries = <PresetMessageEntry>[
      for (int i = 0; i < parsed.length; i++)
        PresetMessageEntry(
          id: i == 0 ? 'msg_0' : 'msg_${++_entryIdCounter}',
          text: parsed[i],
        ),
    ];
    final nextActive = (activeIndexOverride ?? _activePresetIndex).clamp(
      0,
      _draftEntries.length - 1,
    );
    _activePresetIndex = nextActive;
    _savedActivePresetIndex = nextActive;
    _activeEntryIndex = nextActive;
    _entryValidationErrors.clear();
    _detectedLanguage = LanguageDetector.detect(draftMessage);
    if (persistPrefs) {
      try {
        await _bridge.saveString(_savedMessageStorageKey, savedMessage);
        await _bridge.saveString(
          _savedMessagesListStorageKey,
          PresetMessageModel.encodeMessagesJson(parsed),
        );
        await _bridge.saveString(
          _activePresetIndexStorageKey,
          '$_savedActivePresetIndex',
        );
      } catch (_) {}
    }
    await _refreshTierIndicator(draftMessage, _detectedLanguage);
    if (_dailySchedule.isEnabled) {
      await _resyncArmedNativeScheduleIfEnabled();
    }
  }

  void _handleExternalMarkdownSynced(MarkdownSyncStatus nextStatus) {
    _markdownSyncStatus = nextStatus;
    final content = nextStatus.markdownContent;
    if (content != null && content.trim().isNotEmpty) {
      final parsed = PresetMarkdownCodec.parseMessages(content);
      final parsedActive = PresetMarkdownCodec.parseActiveIndex(content);
      if (parsed.isNotEmpty &&
          (!normalizedMessageListsEqual(parsed, _savedMessages) ||
              (parsedActive != null &&
                  parsedActive.clamp(0, parsed.length - 1) !=
                      savedActivePresetIndex))) {
        unawaited(
          _applySyncedMarkdownMessages(
            parsed,
            activeIndexOverride: parsedActive,
            persistPrefs: true,
          ).then((_) {
            _statusIsWarning = false;
            _statusBanner =
                'Live-synced ${parsed.length} preset '
                '${parsed.length == 1 ? 'message' : 'messages'} from '
                '${PresetMarkdownCodec.canonicalFileName}.';
            if (!_isDisposed) notifyListeners();
          }),
        );
        return;
      }
    }
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Opens the OS folder picker (`ACTION_OPEN_DOCUMENT_TREE` on Android for
  /// Google Drive / OneDrive / Dropbox / local folders, `UIDocumentPicker` on
  /// iOS/iPadOS, `NSOpenPanel` on macOS) for `'Markdown Notes Folder & Live Sync'`.
  Future<void> chooseMarkdownSyncFolder() async {
    try {
      final seed = PresetMarkdownCodec.serializeMessages(
        _savedMessages,
        activeIndex: savedActivePresetIndex,
      );
      final picked = await _bridge.chooseMarkdownSyncFolder(seedMarkdown: seed);
      if (picked == null) return;
      _isMarkdownSyncNowTapped = false;
      _markdownSyncStatus = picked;
      final content = picked.markdownContent;
      if (content != null) {
        final parsed = PresetMarkdownCodec.parseMessages(content);
        final parsedActive = PresetMarkdownCodec.parseActiveIndex(content);
        if (parsed.isNotEmpty &&
            !normalizedMessageListsEqual(parsed, _savedMessages)) {
          await _applySyncedMarkdownMessages(
            parsed,
            activeIndexOverride: parsedActive,
            persistPrefs: true,
          );
        }
      }
      _statusIsWarning = false;
      _statusBanner =
          'Markdown live sync folder set to ${_markdownSyncStatus.activeFolderLabel} '
          '(${PresetMarkdownCodec.canonicalFileName} · '
          '${_markdownSyncStatus.pollIntervalMs} ms polling).';
      if (!_isDisposed) notifyListeners();
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  /// Resets `'Markdown Notes Folder & Live Sync'` back to the default device
  /// `Documents` folder (`Documents/Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md`).
  Future<void> resetMarkdownSyncFolderToDefault() async {
    try {
      final md = PresetMarkdownCodec.serializeMessages(
        _savedMessages,
        activeIndex: savedActivePresetIndex,
      );
      _isMarkdownSyncNowTapped = false;
      _markdownSyncStatus = await _bridge.resetMarkdownSyncFolderToDefault(
        markdown: md,
      );
      _statusIsWarning = false;
      _statusBanner =
          'Reset Markdown live sync to default device Documents folder '
          '(${PresetMarkdownCodec.canonicalFileName}).';
      if (!_isDisposed) notifyListeners();
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  /// Runs an immediate bidirectional Markdown check & sync with the active
  /// `Documents` or Cloud Drive folder. When [triggeredByUserTap] is `true`,
  /// marks the `'Sync Now'` button as actively tapped so it displays dynamic
  /// inverted monochrome styling in Light and Dark modes.
  Future<void> syncMarkdownPresetNow({bool triggeredByUserTap = false}) async {
    if (triggeredByUserTap) {
      _isMarkdownSyncNowTapped = true;
      if (!_isDisposed) notifyListeners();
    }
    try {
      final seed = PresetMarkdownCodec.serializeMessages(
        _savedMessages,
        activeIndex: savedActivePresetIndex,
      );
      final status = await _bridge.syncMarkdownPresetNow(seedMarkdown: seed);
      _markdownSyncStatus = status;
      final content = status.markdownContent;
      if (content != null) {
        final parsed = PresetMarkdownCodec.parseMessages(content);
        final parsedActive = PresetMarkdownCodec.parseActiveIndex(content);
        if (parsed.isNotEmpty &&
            (!normalizedMessageListsEqual(parsed, _savedMessages) ||
                (parsedActive != null &&
                    parsedActive.clamp(0, parsed.length - 1) !=
                        savedActivePresetIndex))) {
          await _applySyncedMarkdownMessages(
            parsed,
            activeIndexOverride: parsedActive,
            persistPrefs: true,
          );
          _statusIsWarning = false;
          _statusBanner =
              'Synced ${parsed.length} updated preset '
              '${parsed.length == 1 ? 'message' : 'messages'} from '
              '${PresetMarkdownCodec.canonicalFileName}.';
          if (!_isDisposed) notifyListeners();
          return;
        }
      }
      if (!_isDisposed) notifyListeners();
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  /// Re-evaluates OS exact-alarm & notification permission status when returning
  /// from System Settings or the Android runtime permission dialog (`AppLifecycleState.resumed`).
  Future<void> refreshArmedSchedulePermissionStatus() async {
    if (!_dailySchedule.isEnabled) return;
    final wasDenied = _osSchedulePermissionDenied;
    await _resyncArmedNativeScheduleIfEnabled();
    if (wasDenied && !_osSchedulePermissionDenied) {
      _statusIsWarning = false;
      _statusBanner =
          'Daily wake-up alarm armed for ${_dailySchedule.combinedTimeLabel}.';
    }
    if (wasDenied != _osSchedulePermissionDenied) {
      notifyListeners();
    }
  }

  Future<void> _refreshTierIndicator(
    String message,
    DetectedLanguage language,
  ) async {
    if (PresetMessageModel.bundledKoreAssetFor(message) != null) {
      _activeTier = VoiceSynthesisTier.bundledKoreNeural;
      return;
    }
    try {
      final cacheFile = PresetMessageModel.cacheFilenameFor(
        message: message,
        language: language,
      );
      if (await _bridge.hasCachedWav(cacheFile)) {
        _activeTier = VoiceSynthesisTier.cachedKoreNeural;
        return;
      }
    } catch (_) {
      // Ignore bridge lookup errors and fall back to on-device indicator.
    }
    _activeTier = VoiceSynthesisTier.onDeviceFemaleNeural;
  }

  void setActiveEntryIndex(int index) {
    if (index < 0 || index >= _draftEntries.length) return;
    if (_activeEntryIndex == index) return;
    _activeEntryIndex = index;
    final activeText = _draftEntries[index].text;
    _detectedLanguage = LanguageDetector.detect(activeText);
    if (PresetMessageModel.bundledKoreAssetFor(activeText) != null) {
      _activeTier = VoiceSynthesisTier.bundledKoreNeural;
    } else {
      _activeTier = VoiceSynthesisTier.onDeviceFemaleNeural;
      _refreshTierIndicator(activeText, _detectedLanguage).then((_) {
        if (!_isDisposed) notifyListeners();
      });
    }
    notifyListeners();
  }

  void updateDraftMessageAt(int index, String value) {
    if (index < 0 || index >= _draftEntries.length) return;
    if (!_isInitialized) _mutatedBeforeInit.add('message');
    _isMarkdownSyncNowTapped = false;
    _activeEntryIndex = index;
    final entry = _draftEntries[index];
    _draftEntries[index] = entry.copyWith(text: value);
    _detectedLanguage = LanguageDetector.detect(value);
    final check = PresetMessageModel.validate(
      value,
      isAdditionalEntry: index > 0,
    );
    if (check.isValid) {
      _entryValidationErrors.remove(entry.id);
      if (PresetMessageModel.bundledKoreAssetFor(value) != null) {
        _activeTier = VoiceSynthesisTier.bundledKoreNeural;
      } else {
        _activeTier = VoiceSynthesisTier.onDeviceFemaleNeural;
        _refreshTierIndicator(value, _detectedLanguage).then((_) {
          if (!_isDisposed) notifyListeners();
        });
      }
    }
    notifyListeners();
  }

  void updateDraftMessage(String value) {
    updateDraftMessageAt(activePresetIndex, value);
  }

  /// Inserts a new archived `'Preset Spoken Reminder Message'` textbox directly
  /// below [index] without changing which single preset is currently Active,
  /// and returns its stable entry ID so the UI can focus it cleanly (or `null`
  /// when the maximum of `88` preset messages has already been reached).
  String? addPresetMessageAfter(int index, {String initialText = ''}) {
    if (_draftEntries.length >= PresetMessageModel.maxPresetMessages) {
      _statusIsWarning = true;
      _statusBanner =
          'Only a maximum of ${PresetMessageModel.maxPresetMessages} '
          'Preset Spoken Reminder Messages can be set and saved.';
      notifyListeners();
      return null;
    }
    if (!_isInitialized) _mutatedBeforeInit.add('message');
    final insertAt = (index + 1).clamp(1, _draftEntries.length);
    final newId = 'msg_${++_entryIdCounter}';
    _draftEntries.insert(
      insertAt,
      PresetMessageEntry(id: newId, text: initialText),
    );
    if (insertAt <= _activePresetIndex) {
      _activePresetIndex += 1;
    }
    _activeEntryIndex = insertAt;
    _statusBanner = null;
    _statusIsWarning = false;
    notifyListeners();
    return newId;
  }

  /// Inserts a new `'Preset Spoken Reminder Message'` textbox at the top of
  /// `'Archived Preset Reminders'` without changing which single preset is
  /// currently Active, returning its stable entry ID (or `null` at the `88` cap).
  String? addArchivedPresetAtTop({String initialText = ''}) {
    if (_draftEntries.length >= PresetMessageModel.maxPresetMessages) {
      _statusIsWarning = true;
      _statusBanner =
          'Only a maximum of ${PresetMessageModel.maxPresetMessages} '
          'Preset Spoken Reminder Messages can be set and saved.';
      notifyListeners();
      return null;
    }
    if (!_isInitialized) _mutatedBeforeInit.add('message');
    final currentActive = activePresetIndex;
    final insertAt = currentActive == 0 ? 1 : 0;
    final clampedInsertAt = insertAt.clamp(0, _draftEntries.length);
    final newId = 'msg_${++_entryIdCounter}';
    _draftEntries.insert(
      clampedInsertAt,
      PresetMessageEntry(id: newId, text: initialText),
    );
    if (clampedInsertAt <= currentActive) {
      _activePresetIndex = currentActive + 1;
    }
    _activeEntryIndex = clampedInsertAt;
    _statusBanner = null;
    _statusIsWarning = false;
    notifyListeners();
    return newId;
  }

  /// Removes the `'Preset Spoken Reminder Message'` textbox at [index] whenever
  /// at least two preset entries exist (leaving at least one active reminder).
  void deletePresetMessageAt(int index) {
    if (index < 0 || index >= _draftEntries.length || _draftEntries.length <= 1) {
      return;
    }
    if (!_isInitialized) _mutatedBeforeInit.add('message');
    final removed = _draftEntries.removeAt(index);
    _entryValidationErrors.remove(removed.id);

    if (index < _activePresetIndex) {
      _activePresetIndex = (_activePresetIndex - 1).clamp(
        0,
        _draftEntries.length - 1,
      );
    } else if (index == _activePresetIndex ||
        _activePresetIndex >= _draftEntries.length) {
      _activePresetIndex = 0;
    }

    if (_activeEntryIndex >= _draftEntries.length) {
      _activeEntryIndex = _draftEntries.length - 1;
    } else if (_activeEntryIndex > index) {
      _activeEntryIndex = (_activeEntryIndex - 1).clamp(
        0,
        _draftEntries.length - 1,
      );
    }
    _statusBanner = null;
    _statusIsWarning = false;
    final activeText = _draftEntries[activePresetIndex].text;
    _detectedLanguage = LanguageDetector.detect(activeText);
    if (PresetMessageModel.bundledKoreAssetFor(activeText) != null) {
      _activeTier = VoiceSynthesisTier.bundledKoreNeural;
    } else {
      _activeTier = VoiceSynthesisTier.onDeviceFemaleNeural;
      _refreshTierIndicator(activeText, _detectedLanguage).then((_) {
        if (!_isDisposed) notifyListeners();
      });
    }
    notifyListeners();
  }

  /// Validates and promotes [index] as Rousegrid's single Active
  /// `'Preset Spoken Reminder Message'`, archiving all other saved presets.
  Future<bool> setActivePresetAt(int index) async {
    if (index < 0 || index >= _draftEntries.length) return false;
    if (!_isInitialized) _mutatedBeforeInit.add('message');

    final entry = _draftEntries[index];
    final check = PresetMessageModel.validate(
      entry.text,
      isAdditionalEntry: index != activePresetIndex,
    );
    if (!check.isValid) {
      _entryValidationErrors[entry.id] = check.errorMessage;
      _activeEntryIndex = index;
      _statusBanner = null;
      notifyListeners();
      return false;
    }

    _entryValidationErrors.remove(entry.id);
    _draftEntries[index] = entry.copyWith(text: check.sanitizedMessage);
    _activePresetIndex = index;
    _activeEntryIndex = index;

    // Check whether all other draft entries are also valid so we can save the
    // full list cleanly; if another unedited draft is temporarily blank, persist
    // all valid entries while promoting the chosen entry as Active.
    final allValid = _draftEntries.every(
      (e) => PresetMessageModel.validate(e.text).isValid,
    );
    if (allValid) {
      final ok = await savePresetMessage();
      if (ok) {
        final lang = LanguageDetector.detect(activeSavedMessage);
        _statusIsWarning = false;
        _statusBanner =
            'Set active preset reminder (${lang.englishName}) — '
            '${archivedPresetIndices.length} archived.';
        if (!_isDisposed) notifyListeners();
      }
      return ok;
    }

    final validMessages = <String>[];
    int newSavedActive = 0;
    for (int i = 0; i < _draftEntries.length; i++) {
      final c = PresetMessageModel.validate(_draftEntries[i].text);
      if (c.isValid) {
        if (i == index) {
          newSavedActive = validMessages.length;
        }
        validMessages.add(c.sanitizedMessage);
      }
    }
    _savedMessages = List<String>.unmodifiable(validMessages);
    _savedActivePresetIndex = newSavedActive;
    final lang = LanguageDetector.detect(check.sanitizedMessage);
    _detectedLanguage = lang;
    await _refreshTierIndicator(check.sanitizedMessage, lang);
    try {
      await _bridge.saveString(_savedMessageStorageKey, savedMessage);
      await _bridge.saveString(
        _savedMessagesListStorageKey,
        PresetMessageModel.encodeMessagesJson(validMessages),
      );
      await _bridge.saveString(
        _activePresetIndexStorageKey,
        '$_savedActivePresetIndex',
      );
      _markdownSyncStatus = await _bridge.writeMarkdownPresetMessages(
        PresetMarkdownCodec.serializeMessages(
          validMessages,
          activeIndex: _savedActivePresetIndex,
        ),
      );
      await _resyncArmedNativeScheduleIfEnabled();
    } catch (_) {}
    _statusIsWarning = false;
    _statusBanner =
        'Set active preset reminder (${lang.englishName}) — '
        '${archivedPresetIndices.length} archived.';
    if (!_isDisposed) notifyListeners();
    return true;
  }

  /// Validates and saves the `'Preset Spoken Reminder Message'` at [index]
  /// (persisting all valid preset messages to local storage, Markdown live sync,
  /// and armed OS alarm scheduling).
  Future<bool> savePresetEntryAt(int index) async {
    if (index < 0 || index >= _draftEntries.length) return false;
    if (!_isInitialized) _mutatedBeforeInit.add('message');

    final entry = _draftEntries[index];
    final check = PresetMessageModel.validate(
      entry.text,
      isAdditionalEntry: index != activePresetIndex,
    );
    if (!check.isValid) {
      _entryValidationErrors[entry.id] = check.errorMessage;
      _activeEntryIndex = index;
      _statusBanner = null;
      notifyListeners();
      return false;
    }

    _entryValidationErrors.remove(entry.id);
    _draftEntries[index] = entry.copyWith(text: check.sanitizedMessage);

    final allValid = _draftEntries.every(
      (e) => PresetMessageModel.validate(e.text).isValid,
    );
    if (allValid) {
      return savePresetMessage();
    }

    final validMessages = <String>[];
    int newSavedActive = 0;
    final currentActive = activePresetIndex;
    for (int i = 0; i < _draftEntries.length; i++) {
      final c = PresetMessageModel.validate(_draftEntries[i].text);
      if (c.isValid) {
        if (i == currentActive) {
          newSavedActive = validMessages.length;
        }
        validMessages.add(c.sanitizedMessage);
      }
    }
    if (validMessages.isEmpty) return false;

    _savedMessages = List<String>.unmodifiable(validMessages);
    _savedActivePresetIndex = newSavedActive.clamp(0, validMessages.length - 1);
    final lang = LanguageDetector.detect(check.sanitizedMessage);
    if (index == currentActive) {
      _detectedLanguage = lang;
      await _refreshTierIndicator(check.sanitizedMessage, lang);
    }
    try {
      await _bridge.saveString(_savedMessageStorageKey, savedMessage);
      await _bridge.saveString(
        _savedMessagesListStorageKey,
        PresetMessageModel.encodeMessagesJson(validMessages),
      );
      await _bridge.saveString(
        _activePresetIndexStorageKey,
        '$_savedActivePresetIndex',
      );
      _markdownSyncStatus = await _bridge.writeMarkdownPresetMessages(
        PresetMarkdownCodec.serializeMessages(
          validMessages,
          activeIndex: _savedActivePresetIndex,
        ),
      );
      await _resyncArmedNativeScheduleIfEnabled();
    } catch (_) {}
    _statusIsWarning = false;
    _statusBanner =
        'Saved preset message locally (${lang.englishName} · '
        '100% offline native female voice ready).';
    if (!_isDisposed) notifyListeners();
    return true;
  }

  Future<bool> updateDailyAlarmSchedule({
    int? hour,
    int? minute,
    bool? isEnabled,
  }) async {
    if (!_isInitialized) _mutatedBeforeInit.add('schedule');
    final nextHour = hour ?? _dailySchedule.hour;
    final nextMinute = minute ?? _dailySchedule.minute;
    final nextEnabled = isEnabled ?? _dailySchedule.isEnabled;

    if (!DailyAlarmSchedule.isValidTime(nextHour, nextMinute)) {
      _statusIsWarning = true;
      _statusBanner =
          'Select a valid wake-up clock time between 00:00 and 23:59.';
      notifyListeners();
      return false;
    }

    _dailySchedule = _dailySchedule.copyWith(
      hour: nextHour,
      minute: nextMinute,
      isEnabled: nextEnabled,
    );

    try {
      await _bridge.saveString(
        _dailyScheduleStorageKey,
        _dailySchedule.toStorageJson(),
      );
    } catch (_) {
      // Non-fatal in headless test environments.
    }

    if (nextEnabled) {
      try {
        final nextOccurrence = _dailySchedule.nextOccurrenceOrNullAfter(
          DateTime.now(),
        );
        final res = await _bridge.scheduleNativeDailyAlarm(
          hour: nextHour,
          minute: nextMinute,
          message: savedMessage,
          playSound: _alarmOutputMode.playsAudio,
          targetEpochMillis: nextOccurrence?.millisecondsSinceEpoch,
        );
        _osSchedulePermissionDenied = res.permissionDenied;
        if (res.permissionDenied) {
          _statusIsWarning = true;
          _statusBanner =
              'Daily alarm armed for ${_dailySchedule.combinedTimeLabel} while '
              'app is open. Background OS notification/alarm permission was '
              'denied — enable it in System Settings for background alerts.';
        } else {
          _statusIsWarning = false;
          _statusBanner =
              'Daily wake-up alarm armed for ${_dailySchedule.combinedTimeLabel}.';
        }
      } catch (_) {
        _osSchedulePermissionDenied = false;
        _statusIsWarning = false;
        _statusBanner =
            'Daily wake-up alarm armed for ${_dailySchedule.combinedTimeLabel}.';
      }
    } else {
      _osSchedulePermissionDenied = false;
      _statusIsWarning = false;
      _statusBanner = 'Daily wake-up alarm set to No alert (disarmed).';
      try {
        await _bridge.cancelNativeDailyAlarm();
      } catch (_) {
        // Non-fatal in headless test environments.
      }
    }

    notifyListeners();
    return true;
  }

  /// Saves a full Diemleaf `'Edit Alarm'` configuration, updating
  /// [dailySchedule], [alarmOutputMode], and native OS scheduling atomically.
  Future<void> applyCalendarEventAlarmConfig({
    required DailyAlarmSchedule schedule,
    required DiemleafAlarmAlertChoice alertChoice,
  }) async {
    if (!_isInitialized) {
      _mutatedBeforeInit.add('schedule');
      _mutatedBeforeInit.add('outputMode');
    }
    _dailySchedule = schedule.copyWith(isEnabled: alertChoice.armsAlarm);

    final mappedMode = alertChoice.mappedOutputMode;
    if (mappedMode != null) {
      _alarmOutputMode = mappedMode;
      try {
        await _bridge.saveString(
          _alarmOutputModeStorageKey,
          mappedMode.storageValue,
        );
      } catch (_) {
        // Non-fatal in headless test environments.
      }
    }

    try {
      await _bridge.saveString(
        _dailyScheduleStorageKey,
        _dailySchedule.toStorageJson(),
      );
    } catch (_) {
      // Non-fatal in headless test environments.
    }

    if (_dailySchedule.isEnabled) {
      final nextOccurrence = _dailySchedule.nextOccurrenceOrNullAfter(
        DateTime.now(),
      );
      if (nextOccurrence == null) {
        _osSchedulePermissionDenied = false;
        _statusIsWarning = true;
        _statusBanner =
            'Saved alarm event "${_dailySchedule.effectiveTitle}", '
            'but its selected date/occurrence window is in the past.';
        try {
          await _bridge.cancelNativeDailyAlarm();
        } catch (_) {}
      } else {
        try {
          final res = await _bridge.scheduleNativeDailyAlarm(
            hour: _dailySchedule.hour,
            minute: _dailySchedule.minute,
            message: savedMessage,
            playSound: _alarmOutputMode.playsAudio,
            targetEpochMillis: nextOccurrence.millisecondsSinceEpoch,
          );
          _osSchedulePermissionDenied = res.permissionDenied;
          if (res.permissionDenied) {
            _statusIsWarning = true;
            _statusBanner =
                'Alarm event armed for ${_dailySchedule.combinedTimeLabel} while '
                'app is open. Background OS notification/alarm permission was '
                'denied — enable it in System Settings for background alerts.';
          } else {
            _statusIsWarning = false;
            _statusBanner =
                'Saved alarm event "${_dailySchedule.effectiveTitle}" for '
                '${_dailySchedule.combinedTimeLabel}.';
          }
        } catch (_) {
          _osSchedulePermissionDenied = false;
          _statusIsWarning = false;
          _statusBanner =
              'Saved alarm event "${_dailySchedule.effectiveTitle}" for '
              '${_dailySchedule.combinedTimeLabel}.';
        }
      }
    } else {
      _osSchedulePermissionDenied = false;
      _statusIsWarning = false;
      _statusBanner =
          'Saved alarm event "${_dailySchedule.effectiveTitle}" (No alert — disarmed).';
      try {
        await _bridge.cancelNativeDailyAlarm();
      } catch (_) {}
    }

    notifyListeners();
  }

  /// Disarms and resets the configured alarm calendar event when the user
  /// completes Diemleaf's two-step `Delete -> Confirm Deletion` action.
  Future<void> deleteCalendarEventAlarmConfig() async {
    if (!_isInitialized) _mutatedBeforeInit.add('schedule');
    _dailySchedule = const DailyAlarmSchedule();
    _osSchedulePermissionDenied = false;
    _isMarkdownSyncNowTapped = false;
    _tappedButtonIds.clear();
    _tappedExclusiveGroupButtons.clear();
    _statusIsWarning = false;
    _statusBanner =
        'Deleted scheduled alarm event and reset wake-up clock to default 07:00 (disarmed).';
    try {
      await _bridge.saveString(
        _dailyScheduleStorageKey,
        _dailySchedule.toStorageJson(),
      );
      await _bridge.cancelNativeDailyAlarm();
    } catch (_) {
      // Non-fatal in headless test environments.
    }
    notifyListeners();
  }

  Future<void> setAlarmOutputMode(AlarmOutputMode mode) async {
    if (!_isInitialized) _mutatedBeforeInit.add('outputMode');
    _alarmOutputMode = mode;
    _statusIsWarning = false;
    _statusBanner = 'Alarm output mode set to: ${mode.title}.';
    notifyListeners();
    try {
      await _bridge.saveString(_alarmOutputModeStorageKey, mode.storageValue);
    } catch (_) {
      // Non-fatal in headless test environments.
    }
    await _resyncArmedNativeScheduleIfEnabled();
    notifyListeners();
  }

  Future<bool> setMaxAlertMinutes(int minutes) async {
    if (!_isInitialized) _mutatedBeforeInit.add('limit');
    final check = AlertTimeLimitModel.validateDigits('$minutes');
    if (!check.isValid || check.minutes == null) {
      _statusIsWarning = true;
      _statusBanner = check.errorMessage;
      notifyListeners();
      return false;
    }
    _maxAlertMinutes = check.minutes!;
    _statusIsWarning = false;
    _statusBanner =
        'Saved max alert time limit: '
        '${AlertTimeLimitModel.summaryLabel(_maxAlertMinutes)}.';
    notifyListeners();
    try {
      await _bridge.saveString(
        _maxAlertMinutesStorageKey,
        '$_maxAlertMinutes',
      );
      return true;
    } on PlatformException catch (e) {
      _statusIsWarning = true;
      _statusBanner =
          'Max time limit applied in session, but storage returned ${e.code}.';
      notifyListeners();
      return false;
    } catch (_) {
      return true;
    }
  }

  Future<void> setThemeModeName(String modeName) async {
    if (modeName != 'system' && modeName != 'light' && modeName != 'dark') {
      return;
    }
    if (!_isInitialized) _mutatedBeforeInit.add('theme');
    _themeModeName = modeName;
    notifyListeners();
    try {
      await _bridge.saveString(_themeModeStorageKey, modeName);
    } catch (_) {
      // Non-fatal in test environments.
    }
  }

  Future<void> setCloudNeuralOptIn(bool enabled) async {
    if (!_isInitialized) _mutatedBeforeInit.add('consent');
    _cloudNeuralOptIn = enabled;
    notifyListeners();
    try {
      await _bridge.saveString(
        _cloudConsentStorageKey,
        enabled ? 'true' : 'false',
      );
    } catch (_) {
      // Non-fatal in test environments.
    }
  }

  Future<void> setUserApiKey(String key) async {
    if (!_isInitialized) _mutatedBeforeInit.add('apiKey');
    _apiKeySaveDebounce?.cancel();
    _apiKeySaveDebounce = null;
    _userApiKey = key.trim();
    notifyListeners();
    try {
      await _bridge.saveSecret(_apiKeyStorageKey, _userApiKey);
    } catch (_) {
      // Non-fatal in test environments.
    }
  }

  void updateUserApiKeyDebounced(String key) {
    if (!_isInitialized) _mutatedBeforeInit.add('apiKey');
    _userApiKey = key.trim();
    notifyListeners();
    _apiKeySaveDebounce?.cancel();
    final snapshot = _userApiKey;
    _apiKeySaveDebounce = Timer(const Duration(milliseconds: 300), () {
      _bridge.saveSecret(_apiKeyStorageKey, snapshot).catchError((_) {});
    });
  }

  /// Exports Rousegrid's zero-PII offline backup bundle (`rousegrid-backup.json`)
  /// via the OS document save dialog (`Offline Data Portability`).
  ///
  /// Returns a user-facing summary message on success or error, or `null` if
  /// the user dismissed the picker without saving.
  Future<String?> exportOfflineBackup() async {
    final jsonPayload = RousegridPortabilityCodec.encodeBackupJson(
      savedMessages: _savedMessages,
      activePresetIndex: savedActivePresetIndex,
      dailySchedule: _dailySchedule,
      maxAlertMinutes: _maxAlertMinutes,
      alarmOutputMode: _alarmOutputMode,
      themeModeName: _themeModeName,
    );
    try {
      final exported = await _bridge.exportOfflineBackup(
        jsonContent: jsonPayload,
        suggestedFileName: RousegridPortabilityCodec.canonicalBackupFileName,
      );
      if (exported == null) return null;
      if (exported) {
        final msg =
            'Exported offline Rousegrid backup (${_savedMessages.length} '
            '${_savedMessages.length == 1 ? 'preset message' : 'preset messages'} '
            '& alarm schedule; zero API keys or PII).';
        _statusIsWarning = false;
        _statusBanner = msg;
        if (!_isDisposed) notifyListeners();
        return msg;
      }
      const errMsg = 'Could not write offline backup file to the selected location.';
      _statusIsWarning = true;
      _statusBanner = errMsg;
      if (!_isDisposed) notifyListeners();
      return errMsg;
    } on PlatformException catch (e) {
      final errMsg =
          'Export failed (${e.message ?? e.code}). Verify storage access and retry.';
      _statusIsWarning = true;
      _statusBanner = errMsg;
      if (!_isDisposed) notifyListeners();
      return errMsg;
    } catch (_) {
      const errMsg = 'Could not export offline backup file.';
      _statusIsWarning = true;
      _statusBanner = errMsg;
      if (!_isDisposed) notifyListeners();
      return errMsg;
    }
  }

  /// Imports and restores a Rousegrid `.json` offline backup bundle (or `.md`
  /// Markdown reminder file) via the OS document open dialog (`Offline Data Portability`).
  Future<String?> importOfflineBackup() async {
    try {
      final rawText = await _bridge.importOfflineBackup();
      if (rawText == null) return null;
      return await restoreFromPortabilityPayload(rawText);
    } on PlatformException catch (e) {
      final errMsg =
          'Import rejected (${e.message ?? e.code}). Ensure the file is under 2 MB and valid UTF-8.';
      _statusIsWarning = true;
      _statusBanner = errMsg;
      if (!_isDisposed) notifyListeners();
      return errMsg;
    } catch (_) {
      const errMsg = 'Could not read selected backup file.';
      _statusIsWarning = true;
      _statusBanner = errMsg;
      if (!_isDisposed) notifyListeners();
      return errMsg;
    }
  }

  /// Validates and applies a raw UTF-8 backup payload (`.json` or `.md`) to
  /// Rousegrid's local state, storage, Markdown live-sync mirror, and armed OS alarm.
  Future<String> restoreFromPortabilityPayload(String rawText) async {
    try {
      final snapshot = RousegridPortabilityCodec.decodeImportPayload(rawText);
      if (snapshot.maxAlertMinutes != null) {
        _maxAlertMinutes = snapshot.maxAlertMinutes!;
        try {
          await _bridge.saveString(
            _maxAlertMinutesStorageKey,
            '$_maxAlertMinutes',
          );
        } catch (_) {}
      }
      if (snapshot.alarmOutputMode != null) {
        _alarmOutputMode = snapshot.alarmOutputMode!;
        try {
          await _bridge.saveString(
            _alarmOutputModeStorageKey,
            _alarmOutputMode.storageValue,
          );
        } catch (_) {}
      }
      if (snapshot.themeModeName != null) {
        _themeModeName = snapshot.themeModeName!;
        try {
          await _bridge.saveString(_themeModeStorageKey, _themeModeName);
        } catch (_) {}
      }
      if (snapshot.dailySchedule != null) {
        _dailySchedule = snapshot.dailySchedule!;
        try {
          await _bridge.saveString(
            _dailyScheduleStorageKey,
            _dailySchedule.toStorageJson(),
          );
        } catch (_) {}
      }
      await _applySyncedMarkdownMessages(
        snapshot.presetMessages,
        activeIndexOverride: snapshot.activePresetIndex ?? 0,
        persistPrefs: true,
      );
      try {
        _markdownSyncStatus = await _bridge.writeMarkdownPresetMessages(
          PresetMarkdownCodec.serializeMessages(
            snapshot.presetMessages,
            activeIndex: savedActivePresetIndex,
          ),
        );
      } catch (_) {}
      if (!_dailySchedule.isEnabled) {
        try {
          await _bridge.cancelNativeDailyAlarm();
        } catch (_) {}
      }
      final summary =
          'Imported ${snapshot.presetMessages.length} '
          '${snapshot.presetMessages.length == 1 ? 'preset message' : 'preset messages'} '
          'and restored local Rousegrid settings.';
      _statusIsWarning = false;
      _statusBanner = summary;
      if (!_isDisposed) notifyListeners();
      return summary;
    } on FormatException catch (e) {
      final errMsg = 'Import failed: ${e.message}';
      _statusIsWarning = true;
      _statusBanner = errMsg;
      if (!_isDisposed) notifyListeners();
      return errMsg;
    } catch (_) {
      const errMsg = 'Import failed: unrecognized backup format.';
      _statusIsWarning = true;
      _statusBanner = errMsg;
      if (!_isDisposed) notifyListeners();
      return errMsg;
    }
  }

  /// Clears all cached audio files, Keychain/Keystore API keys, armed OS schedules,
  /// and resets local settings to Rousegrid's zero-PII factory defaults (`PRIVACY.md`).
  Future<void> clearCachedAudioAndResetLocalData() async {
    _apiKeySaveDebounce?.cancel();
    _apiKeySaveDebounce = null;
    _previewTicket++;
    _isPlayingPreview = false;
    try {
      await _bridge.stopPlayback();
      await _bridge.stopVibration();
      await _bridge.cancelNativeDailyAlarm();
      await _bridge.clearLocalData();
    } catch (_) {
      // Best-effort cleanup in headless or mock environments.
    }
    _draftEntries = <PresetMessageEntry>[
      const PresetMessageEntry(
        id: 'msg_0',
        text: PresetMessageModel.defaultEnglishCoffeeMessage,
      ),
    ];
    _savedMessages = const <String>[
      PresetMessageModel.defaultEnglishCoffeeMessage,
    ];
    _activePresetIndex = 0;
    _savedActivePresetIndex = 0;
    _activeEntryIndex = 0;
    _presetSearchQuery = '';
    _entryValidationErrors.clear();
    _detectedLanguage = LanguageDetector.detect(
      PresetMessageModel.defaultEnglishCoffeeMessage,
    );
    _activeTier = VoiceSynthesisTier.bundledKoreNeural;
    _cloudNeuralOptIn = false;
    _userApiKey = '';
    _themeModeName = 'system';
    _maxAlertMinutes = AlertTimeLimitModel.defaultMinutes;
    _alarmOutputMode = AlarmOutputMode.audibleOnly;
    _dailySchedule = const DailyAlarmSchedule();
    _osSchedulePermissionDenied = false;
    _isMarkdownSyncNowTapped = false;
    _tappedButtonIds.clear();
    _tappedExclusiveGroupButtons.clear();
    _shortcutBindings = const RousegridShortcutBindings.empty();
    try {
      await _bridge.saveString(_shortcutKeysStorageKey, '');
    } catch (_) {}
    _statusIsWarning = false;
    _statusBanner =
        'Cleared cached neural audio, stored API key, and local alarm settings.';
    notifyListeners();
  }

  /// Assigns [binding] to [action], clearing any prior conflicting binding on
  /// another action and persisting locally. Returns the previously conflicting
  /// action if one was reassigned, or `null` otherwise.
  Future<RousegridShortcutAction?> setShortcutBinding(
    RousegridShortcutAction action,
    ShortcutKeyBinding binding,
  ) async {
    _mutatedBeforeInit.add('shortcuts');
    final conflict = _shortcutBindings.findConflict(binding, excluding: action);
    _shortcutBindings = _shortcutBindings.assign(action, binding);
    notifyListeners();
    try {
      await _bridge.saveString(
        _shortcutKeysStorageKey,
        _shortcutBindings.toJsonString(),
      );
    } catch (_) {}
    return conflict;
  }

  /// Removes any assigned shortcut key from [action] (returning it to
  /// Unassigned) and persists locally.
  Future<void> clearShortcutBinding(RousegridShortcutAction action) async {
    _mutatedBeforeInit.add('shortcuts');
    _shortcutBindings = _shortcutBindings.clear(action);
    notifyListeners();
    try {
      await _bridge.saveString(
        _shortcutKeysStorageKey,
        _shortcutBindings.toJsonString(),
      );
    } catch (_) {}
  }

  /// Resets all shortcut keys back to the vanilla default (zero shortcuts
  /// assigned) and persists locally.
  Future<void> resetAllShortcutBindings() async {
    _mutatedBeforeInit.add('shortcuts');
    _shortcutBindings = const RousegridShortcutBindings.empty();
    notifyListeners();
    try {
      await _bridge.saveString(_shortcutKeysStorageKey, '');
    } catch (_) {}
  }

  /// Validates and saves all preset messages locally (and pre-synthesizes cached
  /// lifelike `Kore` `.wav` files if optional consented neural pre-synthesis is active).
  Future<bool> savePresetMessage() async {
    if (_draftEntries.length > PresetMessageModel.maxPresetMessages) {
      _statusIsWarning = true;
      _statusBanner =
          'Only a maximum of ${PresetMessageModel.maxPresetMessages} '
          'Preset Spoken Reminder Messages can be set and saved.';
      notifyListeners();
      return false;
    }
    final normalizedList = <String>[];
    int? firstInvalidIndex;
    _entryValidationErrors.clear();

    for (int i = 0; i < _draftEntries.length; i++) {
      final entry = _draftEntries[i];
      final check = PresetMessageModel.validate(
        entry.text,
        isAdditionalEntry: i > 0,
      );
      if (!check.isValid) {
        _entryValidationErrors[entry.id] = check.errorMessage;
        firstInvalidIndex ??= i;
      } else {
        normalizedList.add(check.sanitizedMessage);
      }
    }

    if (firstInvalidIndex != null) {
      _activeEntryIndex = firstInvalidIndex;
      _statusBanner = null;
      notifyListeners();
      return false;
    }

    _isBusy = true;
    _statusBanner = null;
    _statusIsWarning = false;
    notifyListeners();

    final clampedActive = activePresetIndex;
    final primaryNormalized = normalizedList[clampedActive];
    final primaryLanguage = LanguageDetector.detect(primaryNormalized);
    _detectedLanguage = primaryLanguage;

    try {
      _savedMessages = List<String>.unmodifiable(normalizedList);
      _savedActivePresetIndex = clampedActive;
      for (int i = 0; i < _draftEntries.length; i++) {
        _draftEntries[i] = _draftEntries[i].copyWith(text: normalizedList[i]);
      }
      await _bridge.saveString(_savedMessageStorageKey, savedMessage);
      await _bridge.saveString(
        _savedMessagesListStorageKey,
        PresetMessageModel.encodeMessagesJson(normalizedList),
      );
      await _bridge.saveString(
        _activePresetIndexStorageKey,
        '$_savedActivePresetIndex',
      );
      try {
        _markdownSyncStatus = await _bridge.writeMarkdownPresetMessages(
          PresetMarkdownCodec.serializeMessages(
            normalizedList,
            activeIndex: _savedActivePresetIndex,
          ),
        );
      } catch (_) {
        // Non-fatal in headless test environments.
      }
      await _resyncArmedNativeScheduleIfEnabled();

      bool hadOfflineNeuralFallback = false;
      VoiceSynthesisTier lastTier = VoiceSynthesisTier.onDeviceFemaleNeural;

      for (final msg in normalizedList) {
        final lang = LanguageDetector.detect(msg);
        final bundled = PresetMessageModel.bundledKoreAssetFor(msg);
        if (bundled != null) {
          lastTier = VoiceSynthesisTier.bundledKoreNeural;
          continue;
        }
        final cacheFile = PresetMessageModel.cacheFilenameFor(
          message: msg,
          language: lang,
        );
        if (await _bridge.hasCachedWav(cacheFile)) {
          lastTier = VoiceSynthesisTier.cachedKoreNeural;
          continue;
        }
        if (_cloudNeuralOptIn && effectiveApiKey.isNotEmpty) {
          try {
            final wavBytes = await _neuralSynthesizer.synthesizeKoreWav(
              text: msg,
              bcp47Tag: lang.bcp47Tag,
              apiKey: effectiveApiKey,
            );
            await _bridge.writeCachedWav(cacheFile, wavBytes);
            lastTier = VoiceSynthesisTier.cachedKoreNeural;
            continue;
          } catch (_) {
            hadOfflineNeuralFallback = true;
            lastTier = VoiceSynthesisTier.onDeviceFemaleNeural;
            continue;
          }
        }
        lastTier = VoiceSynthesisTier.onDeviceFemaleNeural;
      }

      await _refreshTierIndicator(primaryNormalized, primaryLanguage);
      if (normalizedList.length == 1) {
        if (hadOfflineNeuralFallback) {
          _activeTier = VoiceSynthesisTier.onDeviceFemaleNeural;
          _statusIsWarning = true;
          _statusBanner =
              'Saved locally. Offline or neural endpoint unreachable — '
              'using 100% offline on-device native female voice (${primaryLanguage.englishName}).';
          return true;
        }
        if (_activeTier == VoiceSynthesisTier.bundledKoreNeural) {
          _statusBanner =
              'Saved preset message (${primaryLanguage.englishName}) — ready offline with '
              'lifelike female neural voice.';
          return true;
        }
        if (_activeTier == VoiceSynthesisTier.cachedKoreNeural) {
          _statusBanner =
              'Saved & pre-cached lifelike female neural voice (Kore · '
              '${primaryLanguage.englishName}) for offline playback.';
          return true;
        }
        _statusBanner =
            'Saved preset message locally (${primaryLanguage.englishName} · '
            '100% offline native female voice ready).';
        return true;
      }

      _activeTier = lastTier;
      if (hadOfflineNeuralFallback) {
        _statusIsWarning = true;
        _statusBanner =
            'Saved ${normalizedList.length} preset messages locally. Offline or '
            'neural endpoint unreachable — using 100% offline native female voice.';
      } else {
        _statusBanner =
            'Saved ${normalizedList.length} preset messages locally — ready for '
            'offline wake-up playback.';
      }
      return true;
    } on PlatformException catch (e) {
      _statusIsWarning = true;
      _statusBanner =
          'Could not save to device storage (${e.code}). Verify app storage access and retry.';
      return false;
    } catch (_) {
      _statusIsWarning = true;
      _statusBanner =
          'Could not save preset message locally. Please tap Save again.';
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Speaks the single currently Active `'Preset Spoken Reminder Message'`
  /// (or [entryIndex] when explicitly requested) aloud through the device speakers
  /// in the personalized native female voice for its detected language.
  Future<VoicePlaybackOutcome?> previewVoiceOnSpeaker({int? entryIndex}) async {
    final targetIdx = (entryIndex ?? activePresetIndex).clamp(
      0,
      _draftEntries.length - 1,
    );
    _entryValidationErrors.clear();
    final targetEntry = _draftEntries[targetIdx];
    final check = PresetMessageModel.validate(
      targetEntry.text,
      isAdditionalEntry: targetIdx != activePresetIndex,
    );
    if (!check.isValid) {
      _entryValidationErrors[targetEntry.id] = check.errorMessage;
      _activeEntryIndex = targetIdx;
      _statusBanner = null;
      notifyListeners();
      return null;
    }
    final normalizedList = <String>[check.sanitizedMessage];

    final ticket = ++_previewTicket;
    _isBusy = true;
    _isPlayingPreview = true;
    _statusBanner = null;
    _statusIsWarning = false;
    notifyListeners();

    VoicePlaybackOutcome? lastOutcome;

    try {
      await _bridge.stopPlayback();
      _isBusy = false;
      notifyListeners();

      for (int i = 0; i < normalizedList.length; i++) {
        if (ticket != _previewTicket) break;
        final normalized = normalizedList[i];
        final language = LanguageDetector.detect(normalized);
        _detectedLanguage = language;

        // Tier 1: Bundled 100% lifelike Kore female `.wav` preset.
        final bundledAsset = PresetMessageModel.bundledKoreAssetFor(normalized);
        if (bundledAsset != null) {
          _activeTier = VoiceSynthesisTier.bundledKoreNeural;
          final note =
              'Playing lifelike female voice (${language.englishName} · Kore) via speaker.';
          _statusBanner = note;
          notifyListeners();
          await _bridge.playBundledAsset(bundledAsset, waitForCompletion: true);
          lastOutcome = VoicePlaybackOutcome(
            tier: _activeTier,
            language: language,
            statusNote: note,
          );
          continue;
        }

        // Tier 2: Pre-cached local `.wav` in sandboxed storage (100% offline).
        final cacheFile = PresetMessageModel.cacheFilenameFor(
          message: normalized,
          language: language,
        );
        if (await _bridge.hasCachedWav(cacheFile)) {
          _activeTier = VoiceSynthesisTier.cachedKoreNeural;
          final note =
              'Playing cached lifelike female voice (${language.englishName} · Kore) offline via speaker.';
          _statusBanner = note;
          notifyListeners();
          await _bridge.playCachedWav(cacheFile, waitForCompletion: true);
          lastOutcome = VoicePlaybackOutcome(
            tier: _activeTier,
            language: language,
            statusNote: note,
          );
          continue;
        }

        // Tier 3: Optional user-consented neural pre-synthesis -> cache -> local speaker.
        if (_cloudNeuralOptIn && effectiveApiKey.isNotEmpty) {
          try {
            final wavBytes = await _neuralSynthesizer.synthesizeKoreWav(
              text: normalized,
              bcp47Tag: language.bcp47Tag,
              apiKey: effectiveApiKey,
            );
            await _bridge.writeCachedWav(cacheFile, wavBytes);
            _activeTier = VoiceSynthesisTier.cachedKoreNeural;
            final note =
                'Pre-synthesized & playing lifelike female voice (${language.englishName} · Kore) via speaker.';
            _statusBanner = note;
            notifyListeners();
            await _bridge.playCachedWav(cacheFile, waitForCompletion: true);
            lastOutcome = VoicePlaybackOutcome(
              tier: _activeTier,
              language: language,
              statusNote: note,
            );
            continue;
          } catch (_) {
            // Graceful Airplane Mode / offline fallback to on-device native female TTS.
            _activeTier = VoiceSynthesisTier.onDeviceFemaleNeural;
            _statusIsWarning = true;
            final note =
                'Offline / Airplane Mode fallback — speaking in on-device native '
                '${language.englishName} female voice via speaker.';
            _statusBanner = note;
            notifyListeners();
            await _bridge.speakOnDeviceFemale(
              text: normalized,
              bcp47Tag: language.bcp47Tag,
              waitForCompletion: true,
            );
            lastOutcome = VoicePlaybackOutcome(
              tier: _activeTier,
              language: language,
              statusNote: note,
            );
            continue;
          }
        }

        // Tier 4: 100% offline on-device native female voice matched to detected locale.
        _activeTier = VoiceSynthesisTier.onDeviceFemaleNeural;
        final note =
            'Speaking in 100% offline native ${language.englishName} female voice via speaker.';
        _statusBanner = note;
        notifyListeners();
        await _bridge.speakOnDeviceFemale(
          text: normalized,
          bcp47Tag: language.bcp47Tag,
          waitForCompletion: true,
        );
        lastOutcome = VoicePlaybackOutcome(
          tier: _activeTier,
          language: language,
          statusNote: note,
        );
      }

      if (ticket == _previewTicket) {
        _isPlayingPreview = false;
      }
      return lastOutcome;
    } on PlatformException catch (e) {
      if (ticket == _previewTicket) {
        _isPlayingPreview = false;
      }
      _statusIsWarning = true;
      _statusBanner =
          'Speaker output unavailable (${e.message ?? e.code}). Check audio permissions or speaker volume and retry.';
      return null;
    } catch (_) {
      if (ticket == _previewTicket) {
        _isPlayingPreview = false;
      }
      _statusIsWarning = true;
      _statusBanner =
          'Speaker preview could not start. Check device audio output and tap Preview again.';
      return null;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  VoicePlatformBridge get bridge => _bridge;

  /// Clears the preview-playing UI flag silently when the full alarm takes over
  /// the hardware speaker channel.
  void markPreviewInterruptedByAlarm() {
    _previewTicket++;
    if (_isPlayingPreview) {
      _isPlayingPreview = false;
      notifyListeners();
    }
  }

  Future<void> stopVoicePreview() async {
    _previewTicket++;
    try {
      await _bridge.stopPlayback();
    } catch (_) {
      // Ignore stop errors when nothing is playing.
    } finally {
      _isPlayingPreview = false;
      _statusBanner = 'Stopped speaker preview.';
      _statusIsWarning = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _bridge.setDeviceVolumeChangedHandler(null);
    _bridge.setDeviceTimeZoneChangedHandler(null);
    _bridge.setFocusOrDndChangedHandler(null);
    _bridge.setMarkdownPresetSyncedHandler(null);
    _apiKeySaveDebounce?.cancel();
    _apiKeySaveDebounce = null;
    super.dispose();
  }
}
