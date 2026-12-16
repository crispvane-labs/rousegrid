import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../alarm/device_timezone_info.dart';
import '../alarm/focus_dnd_status.dart';
import '../interop/preset_markdown_codec.dart';
import 'language_detector.dart';
import 'preset_message_model.dart';

/// Result returned when previewing or pre-synthesizing a preset reminder message.
class VoicePlaybackOutcome {
  const VoicePlaybackOutcome({
    required this.tier,
    required this.language,
    this.statusNote,
  });

  final VoiceSynthesisTier tier;
  final DetectedLanguage language;
  final String? statusNote;
}

/// Result of registering or updating an OS-level background daily alarm/notification.
class NativeAlarmScheduleResult {
  const NativeAlarmScheduleResult({
    required this.osScheduled,
    required this.permissionDenied,
  });

  final bool osScheduled;
  final bool permissionDenied;
}

/// Abstract platform contract for local persistence, cached `.wav` storage,
/// speaker playback (both immediate-return and await-completion), and
/// on-device native female TTS.
abstract class VoicePlatformBridge {
  Future<String?> loadString(String key);
  Future<void> saveString(String key, String value);
  Future<String?> loadSecret(String key) => loadString(key);
  Future<void> saveSecret(String key, String value) => saveString(key, value);
  Future<void> clearLocalData() async {}
  Future<bool> hasCachedWav(String filename);
  Future<String> writeCachedWav(String filename, Uint8List wavBytes);
  Future<void> playBundledAsset(
    String assetPath, {
    bool waitForCompletion = false,
  });
  Future<void> playWavBytes(
    Uint8List wavBytes, {
    bool waitForCompletion = false,
  });
  Future<void> playCachedWav(
    String filename, {
    bool waitForCompletion = false,
  });
  Future<void> speakOnDeviceFemale({
    required String text,
    required String bcp47Tag,
    bool waitForCompletion = false,
  });
  Future<void> triggerVibrationPulse({int? durationMs});
  Future<void> stopVibration();
  Future<void> stopPlayback();
  Future<NativeAlarmScheduleResult> scheduleNativeDailyAlarm({
    required int hour,
    required int minute,
    required String message,
    required bool playSound,
    int? targetEpochMillis,
  });
  Future<void> cancelNativeDailyAlarm();
  Future<void> openOsAlarmPermissionSettings() async {}
  Future<double> getDeviceVolumeLevel() async => 1.0;
  void setDeviceVolumeChangedHandler(
    void Function(double volumeLevel)? handler,
  ) {}
  Future<DeviceTimeZoneInfo> getDeviceTimeZoneInfo() async =>
      DeviceTimeZoneInfo.fromSystemClock();
  void setDeviceTimeZoneChangedHandler(
    void Function(DeviceTimeZoneInfo info)? handler,
  ) {}
  Future<FocusDndStatus> getFocusOrDndStatus() async =>
      const FocusDndStatus(isActive: false);
  void setFocusOrDndChangedHandler(
    void Function(FocusDndStatus status)? handler,
  ) {}
  Future<MarkdownSyncStatus> getMarkdownSyncStatus() async =>
      const MarkdownSyncStatus();
  Future<MarkdownSyncStatus> writeMarkdownPresetMessages(
    String markdown,
  ) async => MarkdownSyncStatus(markdownContent: markdown);
  Future<MarkdownSyncStatus> syncMarkdownPresetNow({
    String? seedMarkdown,
  }) async => MarkdownSyncStatus(markdownContent: seedMarkdown);
  Future<MarkdownSyncStatus?> chooseMarkdownSyncFolder({
    String? seedMarkdown,
  }) async => null;
  Future<MarkdownSyncStatus> resetMarkdownSyncFolderToDefault({
    required String markdown,
  }) async => MarkdownSyncStatus(markdownContent: markdown);
  void setMarkdownPresetSyncedHandler(
    void Function(MarkdownSyncStatus status)? handler,
  ) {}
  Future<bool?> exportOfflineBackup({
    required String jsonContent,
    String suggestedFileName = 'rousegrid-backup.json',
  }) async => null;
  Future<String?> importOfflineBackup() async => null;
  Future<bool> consumePendingAlarmTrigger() async => false;
  void setNativeAlarmTriggerHandler(Future<void> Function()? handler) {}
}

/// Production bridge communicating with Swift (`iOS`/`macOS`) and Kotlin (`Android`)
/// over `com.crispvanelabs.rousegrid/voice` with zero third-party plugin dependencies.
class MethodChannelVoiceBridge implements VoicePlatformBridge {
  MethodChannelVoiceBridge({
    MethodChannel? channel,
  }) : _channel =
            channel ?? const MethodChannel('com.crispvanelabs.rousegrid/voice');

  final MethodChannel _channel;
  Future<void> Function()? _nativeAlarmTriggerHandler;
  void Function(double volumeLevel)? _deviceVolumeChangedHandler;
  void Function(DeviceTimeZoneInfo info)? _deviceTimeZoneChangedHandler;
  void Function(FocusDndStatus status)? _focusOrDndChangedHandler;
  void Function(MarkdownSyncStatus status)? _markdownPresetSyncedHandler;

  @override
  Future<String?> loadString(String key) async {
    return _channel.invokeMethod<String>('loadString', {'key': key});
  }

  @override
  Future<void> saveString(String key, String value) async {
    await _channel.invokeMethod<void>('saveString', {
      'key': key,
      'value': value,
    });
  }

  @override
  Future<String?> loadSecret(String key) async {
    return _channel.invokeMethod<String>('loadSecret', {'key': key});
  }

  @override
  Future<void> saveSecret(String key, String value) async {
    await _channel.invokeMethod<void>('saveSecret', {
      'key': key,
      'value': value,
    });
  }

  @override
  Future<void> clearLocalData() async {
    await _channel.invokeMethod<void>('clearLocalData');
  }

  @override
  Future<bool> hasCachedWav(String filename) async {
    final exists = await _channel.invokeMethod<bool>('hasCachedWav', {
      'filename': filename,
    });
    return exists ?? false;
  }

  @override
  Future<String> writeCachedWav(String filename, Uint8List wavBytes) async {
    final path = await _channel.invokeMethod<String>('writeCachedWav', {
      'filename': filename,
      'bytes': wavBytes,
    });
    return path ?? filename;
  }

  @override
  Future<void> playBundledAsset(
    String assetPath, {
    bool waitForCompletion = false,
  }) async {
    final byteData = await rootBundle.load(assetPath);
    final wavBytes = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    await playWavBytes(wavBytes, waitForCompletion: waitForCompletion);
  }

  @override
  Future<void> playWavBytes(
    Uint8List wavBytes, {
    bool waitForCompletion = false,
  }) async {
    await _channel.invokeMethod<void>('playWavBytes', {
      'bytes': wavBytes,
      'waitForCompletion': waitForCompletion,
    });
  }

  @override
  Future<void> playCachedWav(
    String filename, {
    bool waitForCompletion = false,
  }) async {
    await _channel.invokeMethod<void>('playCachedWav', {
      'filename': filename,
      'waitForCompletion': waitForCompletion,
    });
  }

  @override
  Future<void> speakOnDeviceFemale({
    required String text,
    required String bcp47Tag,
    bool waitForCompletion = false,
  }) async {
    await _channel.invokeMethod<void>('speakOnDeviceFemale', {
      'text': text,
      'bcp47Tag': bcp47Tag,
      'waitForCompletion': waitForCompletion,
    });
  }

  @override
  Future<void> triggerVibrationPulse({int? durationMs}) async {
    await _channel.invokeMethod<void>(
      'triggerVibrationPulse',
      durationMs != null ? <String, dynamic>{'durationMs': durationMs} : null,
    );
  }

  @override
  Future<void> stopVibration() async {
    await _channel.invokeMethod<void>('stopVibration');
  }

  @override
  Future<void> stopPlayback() async {
    await _channel.invokeMethod<void>('stopPlayback');
  }

  @override
  Future<NativeAlarmScheduleResult> scheduleNativeDailyAlarm({
    required int hour,
    required int minute,
    required String message,
    required bool playSound,
    int? targetEpochMillis,
  }) async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'scheduleNativeDailyAlarm',
      {
        'hour': hour,
        'minute': minute,
        'message': message,
        'playSound': playSound,
        'targetEpochMillis': ?targetEpochMillis,
      },
    );
    return NativeAlarmScheduleResult(
      osScheduled: (map?['osScheduled'] as bool?) ?? false,
      permissionDenied: (map?['permissionDenied'] as bool?) ?? false,
    );
  }

  @override
  Future<void> cancelNativeDailyAlarm() async {
    await _channel.invokeMethod<void>('cancelNativeDailyAlarm');
  }

  @override
  Future<void> openOsAlarmPermissionSettings() async {
    await _channel.invokeMethod<void>('openOsAlarmPermissionSettings');
  }

  @override
  Future<double> getDeviceVolumeLevel() async {
    final level = await _channel.invokeMethod<double>('getDeviceVolumeLevel');
    return (level ?? 1.0).clamp(0.0, 1.0);
  }

  @override
  void setDeviceVolumeChangedHandler(
    void Function(double volumeLevel)? handler,
  ) {
    _deviceVolumeChangedHandler = handler;
    _refreshMethodCallHandler();
  }

  @override
  Future<DeviceTimeZoneInfo> getDeviceTimeZoneInfo() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'getDeviceTimeZoneInfo',
      );
      return DeviceTimeZoneInfo.fromNativeMap(map);
    } catch (_) {
      return DeviceTimeZoneInfo.fromSystemClock();
    }
  }

  @override
  void setDeviceTimeZoneChangedHandler(
    void Function(DeviceTimeZoneInfo info)? handler,
  ) {
    _deviceTimeZoneChangedHandler = handler;
    _refreshMethodCallHandler();
  }

  @override
  Future<FocusDndStatus> getFocusOrDndStatus() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'getFocusOrDndStatus',
      );
      return FocusDndStatus.fromNativeMap(map);
    } catch (_) {
      return FocusDndStatus(
        isActive: FocusDndStatus.probeWindowsFocusAssistIfApplicable(),
        modeLabel: FocusDndStatus.defaultModeLabelForPlatform(),
      );
    }
  }

  @override
  void setFocusOrDndChangedHandler(
    void Function(FocusDndStatus status)? handler,
  ) {
    _focusOrDndChangedHandler = handler;
    _refreshMethodCallHandler();
  }

  @override
  Future<MarkdownSyncStatus> getMarkdownSyncStatus() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'getMarkdownSyncStatus',
      );
      return MarkdownSyncStatus.fromNativeMap(map);
    } catch (_) {
      return const MarkdownSyncStatus();
    }
  }

  @override
  Future<MarkdownSyncStatus> writeMarkdownPresetMessages(
    String markdown,
  ) async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'writeMarkdownPresetMessages',
        {'markdown': markdown},
      );
      return MarkdownSyncStatus.fromNativeMap(map);
    } catch (_) {
      return MarkdownSyncStatus(markdownContent: markdown);
    }
  }

  @override
  Future<MarkdownSyncStatus> syncMarkdownPresetNow({
    String? seedMarkdown,
  }) async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'syncMarkdownPresetNow',
        {'seedMarkdown': ?seedMarkdown},
      );
      return MarkdownSyncStatus.fromNativeMap(map);
    } catch (_) {
      return const MarkdownSyncStatus();
    }
  }

  @override
  Future<MarkdownSyncStatus?> chooseMarkdownSyncFolder({
    String? seedMarkdown,
  }) async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'chooseMarkdownSyncFolder',
        {'seedMarkdown': ?seedMarkdown},
      );
      if (map == null) return null;
      return MarkdownSyncStatus.fromNativeMap(map);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<MarkdownSyncStatus> resetMarkdownSyncFolderToDefault({
    required String markdown,
  }) async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'resetMarkdownSyncFolderToDefault',
        {'markdown': markdown},
      );
      return MarkdownSyncStatus.fromNativeMap(map);
    } catch (_) {
      return MarkdownSyncStatus(markdownContent: markdown);
    }
  }

  @override
  void setMarkdownPresetSyncedHandler(
    void Function(MarkdownSyncStatus status)? handler,
  ) {
    _markdownPresetSyncedHandler = handler;
    _refreshMethodCallHandler();
  }

  @override
  Future<bool?> exportOfflineBackup({
    required String jsonContent,
    String suggestedFileName = 'rousegrid-backup.json',
  }) async {
    return _channel.invokeMethod<bool>('exportOfflineBackup', {
      'jsonContent': jsonContent,
      'suggestedFileName': suggestedFileName,
    });
  }

  @override
  Future<String?> importOfflineBackup() async {
    return _channel.invokeMethod<String>('importOfflineBackup');
  }

  @override
  Future<bool> consumePendingAlarmTrigger() async {
    final triggered = await _channel.invokeMethod<bool>(
      'consumePendingAlarmTrigger',
    );
    return triggered ?? false;
  }

  @override
  void setNativeAlarmTriggerHandler(Future<void> Function()? handler) {
    _nativeAlarmTriggerHandler = handler;
    _refreshMethodCallHandler();
  }

  void _refreshMethodCallHandler() {
    if (_nativeAlarmTriggerHandler == null &&
        _deviceVolumeChangedHandler == null &&
        _deviceTimeZoneChangedHandler == null &&
        _focusOrDndChangedHandler == null &&
        _markdownPresetSyncedHandler == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onNativeAlarmTriggered') {
        await _nativeAlarmTriggerHandler?.call();
      } else if (call.method == 'onDeviceVolumeChanged') {
        final raw = call.arguments;
        double? parsed;
        if (raw is num) {
          parsed = raw.toDouble();
        } else if (raw is Map && raw['volume'] is num) {
          parsed = (raw['volume'] as num).toDouble();
        }
        if (parsed != null) {
          _deviceVolumeChangedHandler?.call(parsed.clamp(0.0, 1.0));
        }
      } else if (call.method == 'onDeviceTimeZoneChanged') {
        final raw = call.arguments;
        final map = raw is Map
            ? raw.map((k, v) => MapEntry(k.toString(), v))
            : null;
        _deviceTimeZoneChangedHandler?.call(
          DeviceTimeZoneInfo.fromNativeMap(map),
        );
      } else if (call.method == 'onFocusOrDndChanged') {
        final raw = call.arguments;
        final map = raw is Map
            ? raw.map((k, v) => MapEntry(k.toString(), v))
            : (raw is bool ? <String, dynamic>{'isActive': raw} : null);
        _focusOrDndChangedHandler?.call(FocusDndStatus.fromNativeMap(map));
      } else if (call.method == 'onMarkdownPresetSynced') {
        final raw = call.arguments;
        final map = raw is Map
            ? raw.map((k, v) => MapEntry(k.toString(), v))
            : null;
        _markdownPresetSyncedHandler?.call(
          MarkdownSyncStatus.fromNativeMap(map),
        );
      }
      return null;
    });
  }
}

/// Optional user-consented (`Apple Guideline 5.1.2(i)` & `EU AI Act Art. 50`)
/// neural TTS pre-synthesizer using free-tier Gemini TTS (`Kore` 24 kHz female voice).
abstract class NeuralVoiceSynthesizer {
  Future<Uint8List> synthesizeKoreWav({
    required String text,
    required String bcp47Tag,
    required String apiKey,
  });
}

class _TerminalHttpAuthException extends HttpException {
  _TerminalHttpAuthException(super.message);
}

class GeminiKoreNeuralSynthesizer implements NeuralVoiceSynthesizer {
  const GeminiKoreNeuralSynthesizer({
    this.timeout = const Duration(seconds: 10),
    this.maxResponseBytes = 8 * 1024 * 1024,
  });

  final Duration timeout;
  final int maxResponseBytes;

  static const List<String> _freeTierModels = [
    'gemini-3.8-flash-lite-tts',
    'gemini-3.8-flash-tts',
    'gemini-2.5-flash-preview-tts',
  ];

  @override
  Future<Uint8List> synthesizeKoreWav({
    required String text,
    required String bcp47Tag,
    required String apiKey,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const SocketException('Missing API key for neural pre-synthesis.');
    }

    final deadline = DateTime.now().add(timeout);
    Object? lastError;
    for (final model in _freeTierModels) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        lastError ??= TimeoutException('Neural TTS synthesis exceeded budget.');
        break;
      }
      try {
        final pcmOrWav = await _requestSingleModel(
          model: model,
          text: text,
          bcp47Tag: bcp47Tag,
          apiKey: trimmedKey,
          requestTimeout: remaining,
        );
        return ensureRiffWav(pcmOrWav, sampleRateHz: 24000);
      } on _TerminalHttpAuthException catch (authError) {
        // Do not retry alternate models on HTTP 400/401/403 bad API key/payload.
        throw SocketException('Neural TTS rejected request: $authError');
      } catch (error) {
        lastError = error;
      }
    }
    throw SocketException('Neural TTS unavailable: $lastError');
  }

  Future<Uint8List> _requestSingleModel({
    required String model,
    required String text,
    required String bcp47Tag,
    required String apiKey,
    required Duration requestTimeout,
  }) async {
    final client = HttpClient()..connectionTimeout = requestTimeout;
    try {
      final uri = Uri.https(
        'generativelanguage.googleapis.com',
        '/v1beta/models/$model:generateContent',
      );
      final request = await client.postUrl(uri).timeout(requestTimeout);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.headers.set('x-goog-api-key', apiKey);

      final payload = jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': text},
            ],
          },
        ],
        'generationConfig': {
          'responseModalities': ['AUDIO'],
          'speechConfig': {
            'languageCode': bcp47Tag,
            'voiceConfig': {
              'prebuiltVoiceConfig': {
                'voiceName': 'Kore',
              },
            },
          },
        },
      });
      request.add(utf8.encode(payload));

      final response = await request.close().timeout(requestTimeout);
      if (response.statusCode == 400 ||
          response.statusCode == 401 ||
          response.statusCode == 403) {
        await response.drain<void>().timeout(requestTimeout);
        throw _TerminalHttpAuthException(
          'HTTP ${response.statusCode} from $model',
        );
      }
      if (response.statusCode != 200) {
        await response.drain<void>().timeout(requestTimeout);
        throw HttpException('HTTP ${response.statusCode} from $model');
      }

      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(requestTimeout)) {
        if (builder.length + chunk.length > maxResponseBytes) {
          throw const FormatException('Neural TTS response exceeded 8 MB cap.');
        }
        builder.add(chunk);
      }
      final body = utf8.decode(builder.takeBytes());

      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        throw const FormatException('Empty TTS candidates');
      }
      final content = (candidates.first as Map<String, dynamic>)['content']
          as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      if (parts == null || parts.isEmpty) {
        throw const FormatException('Empty TTS audio parts');
      }
      final inlineData = (parts.first as Map<String, dynamic>)['inlineData']
          as Map<String, dynamic>?;
      final b64 = inlineData?['data'] as String?;
      if (b64 == null || b64.isEmpty) {
        throw const FormatException('Missing inline audio bytes');
      }
      return base64Decode(b64);
    } finally {
      client.close(force: true);
    }
  }

  /// Wraps raw 16-bit little-endian mono PCM in a standard 44-byte RIFF WAV header
  /// if [audioBytes] is not already a valid `RIFF....WAVE` container.
  static Uint8List ensureRiffWav(
    Uint8List audioBytes, {
    int sampleRateHz = 24000,
    int channels = 1,
    int bitsPerSample = 16,
  }) {
    if (audioBytes.isEmpty) {
      throw const FormatException('Audio payload is empty.');
    }
    final startsWithRiff = audioBytes.length >= 4 &&
        audioBytes[0] == 0x52 && // R
        audioBytes[1] == 0x49 && // I
        audioBytes[2] == 0x46 && // F
        audioBytes[3] == 0x46; // F
    if (startsWithRiff) {
      final hasWaveSignature = audioBytes.length >= 44 &&
          audioBytes[8] == 0x57 && // W
          audioBytes[9] == 0x41 && // A
          audioBytes[10] == 0x56 && // V
          audioBytes[11] == 0x45; // E
      if (!hasWaveSignature) {
        throw const FormatException(
          'RIFF container is not a valid WAVE audio payload.',
        );
      }
      return audioBytes;
    }
    if (bitsPerSample == 16 && audioBytes.length.isOdd) {
      throw const FormatException(
        'Raw 16-bit PCM payload must have even byte length.',
      );
    }

    final byteRate = sampleRateHz * channels * (bitsPerSample ~/ 8);
    final blockAlign = channels * (bitsPerSample ~/ 8);
    final dataLength = audioBytes.length;
    final header = ByteData(44);

    // "RIFF"
    header.setUint8(0, 0x52);
    header.setUint8(1, 0x49);
    header.setUint8(2, 0x46);
    header.setUint8(3, 0x46);
    header.setUint32(4, 36 + dataLength, Endian.little);
    // "WAVE"
    header.setUint8(8, 0x57);
    header.setUint8(9, 0x41);
    header.setUint8(10, 0x56);
    header.setUint8(11, 0x45);
    // "fmt "
    header.setUint8(12, 0x66);
    header.setUint8(13, 0x6D);
    header.setUint8(14, 0x74);
    header.setUint8(15, 0x20);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, sampleRateHz, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    // "data"
    header.setUint8(36, 0x64);
    header.setUint8(37, 0x61);
    header.setUint8(38, 0x74);
    header.setUint8(39, 0x61);
    header.setUint32(40, dataLength, Endian.little);

    final out = Uint8List(44 + dataLength);
    out.setRange(0, 44, header.buffer.asUint8List());
    out.setRange(44, 44 + dataLength, audioBytes);
    return out;
  }
}
