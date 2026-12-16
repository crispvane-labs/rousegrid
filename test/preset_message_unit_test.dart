import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rousegrid/src/alarm/device_timezone_info.dart';
import 'package:rousegrid/src/alarm/focus_dnd_status.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/interop/preset_markdown_codec.dart';
import 'package:rousegrid/src/voice/language_detector.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';
import 'package:rousegrid/src/voice/voice_bridge.dart';

class FakeVoicePlatformBridge implements VoicePlatformBridge {
  final Map<String, String> storage = {};
  final Map<String, String> secretStorage = {};
  final Map<String, Uint8List> cachedWavs = {};

  String? lastPlayedBundledAsset;
  String? lastPlayedCachedWav;
  String? lastOnDeviceText;
  String? lastOnDeviceBcp47;
  int playedWavBytesCount = 0;
  int vibrationPulseCalls = 0;
  final List<int?> vibrationPulseDurationsMs = <int?>[];
  int stopVibrationCalls = 0;
  int scheduleNativeCalls = 0;
  int cancelNativeCalls = 0;
  int openPermissionSettingsCalls = 0;
  int clearLocalDataCalls = 0;
  bool simulateSchedulePermissionDenied = false;
  bool simulatePendingNativeAlarmTrigger = false;
  double simulatedDeviceVolumeLevel = 0.72;
  DeviceTimeZoneInfo simulatedTimeZoneInfo = const DeviceTimeZoneInfo(
    zoneId: 'Australia/Melbourne',
    abbreviation: 'AEDT',
    utcOffsetMinutes: 660,
    isDaylightSaving: true,
  );
  FocusDndStatus simulatedFocusDndStatus = const FocusDndStatus(
    isActive: false,
    modeLabel: 'Do Not Disturb',
  );
  String? simulatedMarkdownContent;
  String simulatedMarkdownFolderLabel = MarkdownSyncStatus.defaultFolderLabel;
  bool simulatedMarkdownIsCustomFolder = false;
  String? simulatedPickedCloudFolderLabel;
  String? simulatedPickedCloudExistingMarkdown;
  int markdownWriteCalls = 0;
  int markdownSyncNowCalls = 0;
  int markdownChooseFolderCalls = 0;
  int markdownResetFolderCalls = 0;
  String? lastExportedBackupJson;
  String? lastExportedSuggestedFileName;
  bool? simulatedExportResult = true;
  String? nextSimulatedImportBackupPayload;
  int exportBackupCalls = 0;
  int importBackupCalls = 0;
  Future<void> Function()? nativeAlarmTriggerHandler;
  void Function(double volumeLevel)? deviceVolumeChangedHandler;
  void Function(DeviceTimeZoneInfo info)? deviceTimeZoneChangedHandler;
  void Function(FocusDndStatus status)? focusOrDndChangedHandler;
  void Function(MarkdownSyncStatus status)? markdownPresetSyncedHandler;
  int stopCalls = 0;
  final List<String> eventTrace = [];
  PlatformException? errorToThrowOnPlay;
  Future<void> Function()? onPlayHook;
  void Function()? onStopHook;

  @override
  Future<String?> loadString(String key) async => storage[key];

  @override
  Future<void> saveString(String key, String value) async {
    if (value.isEmpty) {
      storage.remove(key);
    } else {
      storage[key] = value;
    }
  }

  @override
  Future<String?> loadSecret(String key) async => secretStorage[key];

  @override
  Future<void> saveSecret(String key, String value) async {
    storage.remove(key);
    if (value.trim().isEmpty) {
      secretStorage.remove(key);
    } else {
      secretStorage[key] = value.trim();
    }
  }

  @override
  Future<void> clearLocalData() async {
    clearLocalDataCalls++;
    storage.clear();
    secretStorage.clear();
    cachedWavs.clear();
    eventTrace.add('clearLocalData');
  }

  @override
  Future<bool> hasCachedWav(String filename) async =>
      cachedWavs.containsKey(filename);

  @override
  Future<String> writeCachedWav(String filename, Uint8List wavBytes) async {
    cachedWavs[filename] = wavBytes;
    return '/sandbox/$filename';
  }

  @override
  Future<void> playBundledAsset(
    String assetPath, {
    bool waitForCompletion = false,
  }) async {
    if (errorToThrowOnPlay != null) throw errorToThrowOnPlay!;
    lastPlayedBundledAsset = assetPath;
    eventTrace.add('bundled:$assetPath:wait=$waitForCompletion');
    if (onPlayHook != null) await onPlayHook!();
  }

  @override
  Future<void> playWavBytes(
    Uint8List wavBytes, {
    bool waitForCompletion = false,
  }) async {
    if (errorToThrowOnPlay != null) throw errorToThrowOnPlay!;
    playedWavBytesCount++;
    eventTrace.add('wavBytes:${wavBytes.length}:wait=$waitForCompletion');
    if (onPlayHook != null) await onPlayHook!();
  }

  @override
  Future<void> playCachedWav(
    String filename, {
    bool waitForCompletion = false,
  }) async {
    if (errorToThrowOnPlay != null) throw errorToThrowOnPlay!;
    lastPlayedCachedWav = filename;
    eventTrace.add('cached:$filename:wait=$waitForCompletion');
    if (onPlayHook != null) await onPlayHook!();
  }

  @override
  Future<void> speakOnDeviceFemale({
    required String text,
    required String bcp47Tag,
    bool waitForCompletion = false,
  }) async {
    if (errorToThrowOnPlay != null) throw errorToThrowOnPlay!;
    lastOnDeviceText = text;
    lastOnDeviceBcp47 = bcp47Tag;
    eventTrace.add('onDevice:$bcp47Tag:$text:wait=$waitForCompletion');
    if (onPlayHook != null) await onPlayHook!();
  }

  @override
  Future<void> triggerVibrationPulse({int? durationMs}) async {
    vibrationPulseCalls++;
    vibrationPulseDurationsMs.add(durationMs);
    eventTrace.add('vibratePulse');
  }

  @override
  Future<void> stopVibration() async {
    stopVibrationCalls++;
    eventTrace.add('stopVibration');
  }

  @override
  Future<void> stopPlayback() async {
    stopCalls++;
    eventTrace.add('stopPlayback');
    onStopHook?.call();
  }

  @override
  Future<NativeAlarmScheduleResult> scheduleNativeDailyAlarm({
    required int hour,
    required int minute,
    required String message,
    required bool playSound,
    int? targetEpochMillis,
  }) async {
    scheduleNativeCalls++;
    eventTrace.add('scheduleNative:$hour:$minute:sound=$playSound');
    return NativeAlarmScheduleResult(
      osScheduled: !simulateSchedulePermissionDenied,
      permissionDenied: simulateSchedulePermissionDenied,
    );
  }

  @override
  Future<void> cancelNativeDailyAlarm() async {
    cancelNativeCalls++;
    eventTrace.add('cancelNative');
  }

  @override
  Future<void> openOsAlarmPermissionSettings() async {
    openPermissionSettingsCalls++;
    eventTrace.add('openOsAlarmPermissionSettings');
  }

  @override
  Future<double> getDeviceVolumeLevel() async {
    return simulatedDeviceVolumeLevel;
  }

  @override
  void setDeviceVolumeChangedHandler(
    void Function(double volumeLevel)? handler,
  ) {
    deviceVolumeChangedHandler = handler;
  }

  void emitSimulatedVolumeChange(double nextLevel) {
    simulatedDeviceVolumeLevel = nextLevel;
    deviceVolumeChangedHandler?.call(nextLevel);
  }

  @override
  Future<DeviceTimeZoneInfo> getDeviceTimeZoneInfo() async {
    return simulatedTimeZoneInfo;
  }

  @override
  void setDeviceTimeZoneChangedHandler(
    void Function(DeviceTimeZoneInfo info)? handler,
  ) {
    deviceTimeZoneChangedHandler = handler;
  }

  void emitSimulatedTimeZoneChange(DeviceTimeZoneInfo nextInfo) {
    simulatedTimeZoneInfo = nextInfo;
    deviceTimeZoneChangedHandler?.call(nextInfo);
  }

  @override
  Future<FocusDndStatus> getFocusOrDndStatus() async {
    return simulatedFocusDndStatus;
  }

  @override
  void setFocusOrDndChangedHandler(
    void Function(FocusDndStatus status)? handler,
  ) {
    focusOrDndChangedHandler = handler;
  }

  void emitSimulatedFocusOrDndChange(FocusDndStatus nextStatus) {
    simulatedFocusDndStatus = nextStatus;
    focusOrDndChangedHandler?.call(nextStatus);
  }

  MarkdownSyncStatus _currentFakeMarkdownStatus() => MarkdownSyncStatus(
    activeFolderLabel: simulatedMarkdownFolderLabel,
    fileName: PresetMarkdownCodec.canonicalFileName,
    isCustomFolder: simulatedMarkdownIsCustomFolder,
    isLiveSyncActive: true,
    pollIntervalMs: 500,
    lastPollMicros: 120,
    markdownContent: simulatedMarkdownContent,
  );

  @override
  Future<MarkdownSyncStatus> getMarkdownSyncStatus() async {
    return _currentFakeMarkdownStatus();
  }

  @override
  Future<MarkdownSyncStatus> writeMarkdownPresetMessages(
    String markdown,
  ) async {
    markdownWriteCalls++;
    simulatedMarkdownContent = markdown;
    return _currentFakeMarkdownStatus();
  }

  @override
  Future<MarkdownSyncStatus> syncMarkdownPresetNow({
    String? seedMarkdown,
  }) async {
    markdownSyncNowCalls++;
    if ((simulatedMarkdownContent == null ||
            simulatedMarkdownContent!.trim().isEmpty) &&
        seedMarkdown != null &&
        seedMarkdown.trim().isNotEmpty) {
      simulatedMarkdownContent = seedMarkdown;
    }
    return _currentFakeMarkdownStatus();
  }

  @override
  Future<MarkdownSyncStatus?> chooseMarkdownSyncFolder({
    String? seedMarkdown,
  }) async {
    markdownChooseFolderCalls++;
    if (simulatedPickedCloudFolderLabel == null) return null;
    simulatedMarkdownFolderLabel = simulatedPickedCloudFolderLabel!;
    simulatedMarkdownIsCustomFolder = true;
    if (simulatedPickedCloudExistingMarkdown != null) {
      simulatedMarkdownContent = simulatedPickedCloudExistingMarkdown;
    } else if (seedMarkdown != null && seedMarkdown.isNotEmpty) {
      simulatedMarkdownContent = seedMarkdown;
    }
    return _currentFakeMarkdownStatus();
  }

  @override
  Future<MarkdownSyncStatus> resetMarkdownSyncFolderToDefault({
    required String markdown,
  }) async {
    markdownResetFolderCalls++;
    simulatedMarkdownFolderLabel = MarkdownSyncStatus.defaultFolderLabel;
    simulatedMarkdownIsCustomFolder = false;
    simulatedMarkdownContent = markdown;
    return _currentFakeMarkdownStatus();
  }

  @override
  void setMarkdownPresetSyncedHandler(
    void Function(MarkdownSyncStatus status)? handler,
  ) {
    markdownPresetSyncedHandler = handler;
  }

  void emitSimulatedExternalMarkdownEdit(String externalMarkdown) {
    simulatedMarkdownContent = externalMarkdown;
    markdownPresetSyncedHandler?.call(_currentFakeMarkdownStatus());
  }

  @override
  Future<bool?> exportOfflineBackup({
    required String jsonContent,
    String suggestedFileName = 'rousegrid-backup.json',
  }) async {
    exportBackupCalls++;
    lastExportedBackupJson = jsonContent;
    lastExportedSuggestedFileName = suggestedFileName;
    return simulatedExportResult;
  }

  @override
  Future<String?> importOfflineBackup() async {
    importBackupCalls++;
    return nextSimulatedImportBackupPayload;
  }

  @override
  Future<bool> consumePendingAlarmTrigger() async {
    final wasPending = simulatePendingNativeAlarmTrigger;
    simulatePendingNativeAlarmTrigger = false;
    eventTrace.add('consumePending:$wasPending');
    return wasPending;
  }

  @override
  void setNativeAlarmTriggerHandler(Future<void> Function()? handler) {
    nativeAlarmTriggerHandler = handler;
  }
}

class FakeNeuralSynthesizer implements NeuralVoiceSynthesizer {
  FakeNeuralSynthesizer({this.shouldFailOffline = false});

  bool shouldFailOffline;
  int calls = 0;

  @override
  Future<Uint8List> synthesizeKoreWav({
    required String text,
    required String bcp47Tag,
    required String apiKey,
  }) async {
    calls++;
    if (shouldFailOffline) {
      throw const SocketException('Simulated Airplane Mode');
    }
    return GeminiKoreNeuralSynthesizer.ensureRiffWav(
      Uint8List.fromList([0, 1, 2, 3, 4, 5, 6, 7]),
    );
  }
}

void main() {
  group('LanguageDetector multilingual detection', () {
    test('detects English by default', () {
      final res = LanguageDetector.detect(
        'Do not drink coffee right after waking up.',
      );
      expect(res.bcp47Tag, 'en-AU');
      expect(res.isRtl, isFalse);
    });

    test('detects Simplified Mandarin Chinese (zh-CN)', () {
      final res = LanguageDetector.detect('刚睡醒请先不要喝咖啡，先喝一杯温水。');
      expect(res.bcp47Tag, 'zh-CN');
      expect(res.englishName, 'Mandarin Chinese');
    });

    test('detects Traditional Mandarin Chinese (zh-TW)', () {
      final res = LanguageDetector.detect('剛睡醒請先不要喝咖啡，先喝一杯溫水。');
      expect(res.bcp47Tag, 'zh-TW');
    });

    test('detects Japanese, Korean, Vietnamese, Spanish, French, German, Arabic', () {
      expect(
        LanguageDetector.detect('朝起きてすぐにコーヒーを飲まないでください').bcp47Tag,
        'ja-JP',
      );
      expect(
        LanguageDetector.detect('아침에 일어나자마자 커피를 마시지 마세요').bcp47Tag,
        'ko-KR',
      );
      expect(
        LanguageDetector.detect('Buổi sáng mới thức dậy đừng uống cà phê ngay')
            .bcp47Tag,
        'vi-VN',
      );
      expect(
        LanguageDetector.detect(
          'Por favor no bebas café al despertar por la mañana',
        ).bcp47Tag,
        'es-ES',
      );
      expect(
        LanguageDetector.detect(
          'Bonjour, ne bois pas de café le matin au réveil',
        ).bcp47Tag,
        'fr-FR',
      );
      expect(
        LanguageDetector.detect(
          'Guten Morgen, bitte keinen Kaffee nach dem Aufwachen trinken',
        ).bcp47Tag,
        'de-DE',
      );
      final arabic = LanguageDetector.detect(
        'صباح الخير لا تشرب القهوة فور الاستيقاظ',
      );
      expect(arabic.bcp47Tag, 'ar-SA');
      expect(arabic.isRtl, isTrue);
    });
  });

  group('PresetMessageModel validation & WAV header framing', () {
    test('rejects empty, whitespace, symbol-only, and >280 char inputs', () {
      expect(PresetMessageModel.validate('').isValid, isFalse);
      expect(PresetMessageModel.validate('   \n\t  ').isValid, isFalse);
      expect(PresetMessageModel.validate('--- !!! ???').isValid, isFalse);
      expect(
        PresetMessageModel.validate('a' * 281).isValid,
        isFalse,
      );
    });

    test('accepts valid multi-language text and resolves bundled Kore assets', () {
      final en = PresetMessageModel.validate(
        PresetMessageModel.defaultEnglishCoffeeMessage,
      );
      expect(en.isValid, isTrue);
      expect(
        PresetMessageModel.bundledKoreAssetFor(en.sanitizedMessage),
        PresetMessageModel.bundledEnglishAsset,
      );

      final zh = PresetMessageModel.validate(
        PresetMessageModel.defaultMandarinCoffeeMessage,
      );
      expect(zh.isValid, isTrue);
      expect(
        PresetMessageModel.bundledKoreAssetFor(zh.sanitizedMessage),
        PresetMessageModel.bundledMandarinAsset,
      );
    });

    test('ensureRiffWav prepends valid 44-byte 24kHz mono PCM header', () {
      final rawPcm = Uint8List.fromList(List<int>.filled(100, 42));
      final wav = GeminiKoreNeuralSynthesizer.ensureRiffWav(rawPcm);
      expect(wav.length, 144);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      final bd = ByteData.sublistView(wav);
      expect(bd.getUint32(24, Endian.little), 24000);
      expect(bd.getUint16(22, Endian.little), 1);
      expect(bd.getUint16(34, Endian.little), 16);
      // Passing an already-framed RIFF buffer is idempotent.
      expect(GeminiKoreNeuralSynthesizer.ensureRiffWav(wav).length, 144);
    });
  });

  group('PresetMessageController offline, neural cache, and error resilience', () {
    test('plays bundled Kore female WAV for default English and Mandarin presets', () async {
      final bridge = FakeVoicePlatformBridge();
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      final enOutcome = await controller.previewVoiceOnSpeaker();
      expect(enOutcome?.tier, VoiceSynthesisTier.bundledKoreNeural);
      expect(
        bridge.lastPlayedBundledAsset,
        PresetMessageModel.bundledEnglishAsset,
      );

      controller.applyExamplePreset(
        PresetMessageModel.defaultMandarinCoffeeMessage,
      );
      final zhOutcome = await controller.previewVoiceOnSpeaker();
      expect(zhOutcome?.tier, VoiceSynthesisTier.bundledKoreNeural);
      expect(zhOutcome?.language.bcp47Tag, 'zh-CN');
      expect(
        bridge.lastPlayedBundledAsset,
        PresetMessageModel.bundledMandarinAsset,
      );
    });

    test('falls back cleanly to on-device native female voice in Airplane Mode', () async {
      final bridge = FakeVoicePlatformBridge();
      final synth = FakeNeuralSynthesizer(shouldFailOffline: true);
      final controller = PresetMessageController(
        bridge: bridge,
        neuralSynthesizer: synth,
      );
      await controller.initialize();
      await controller.setCloudNeuralOptIn(true);
      await controller.setUserApiKey('test_local_key');

      controller.updateDraftMessage('早上醒来先做十次深呼吸，不要喝咖啡。');
      final outcome = await controller.previewVoiceOnSpeaker();

      expect(synth.calls, 1);
      expect(outcome?.tier, VoiceSynthesisTier.onDeviceFemaleNeural);
      expect(bridge.lastOnDeviceBcp47, 'zh-CN');
      expect(controller.statusIsWarning, isTrue);
    });

    test('caches custom neural Kore WAV when opted-in online and reuses offline', () async {
      final bridge = FakeVoicePlatformBridge();
      final synth = FakeNeuralSynthesizer(shouldFailOffline: false);
      final controller = PresetMessageController(
        bridge: bridge,
        neuralSynthesizer: synth,
      );
      await controller.initialize();
      await controller.setCloudNeuralOptIn(true);
      await controller.setUserApiKey('test_local_key');

      controller.updateDraftMessage('醒来后先喝温水，三十分钟内不要碰咖啡。');
      final saved = await controller.savePresetMessage();
      expect(saved, isTrue);
      expect(synth.calls, 1);
      expect(controller.activeTier, VoiceSynthesisTier.cachedKoreNeural);

      // Now turn on simulated Airplane Mode: playback uses cached local WAV with 0 network calls!
      synth.shouldFailOffline = true;
      final preview = await controller.previewVoiceOnSpeaker();
      expect(synth.calls, 1);
      expect(preview?.tier, VoiceSynthesisTier.cachedKoreNeural);
      expect(bridge.lastPlayedCachedWav, isNotNull);
    });

    test('handles denied/unavailable speaker output without crashing', () async {
      final bridge = FakeVoicePlatformBridge()
        ..errorToThrowOnPlay = PlatformException(
          code: 'AUDIO_DENIED',
          message: 'Audio session unavailable',
        );
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      final outcome = await controller.previewVoiceOnSpeaker();
      expect(outcome, isNull);
      expect(controller.statusIsWarning, isTrue);
      expect(controller.statusBanner, contains('Speaker output unavailable'));
    });
  });
}
