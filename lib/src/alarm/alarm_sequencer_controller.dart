import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../voice/language_detector.dart';
import '../voice/preset_message_model.dart';
import '../voice/voice_bridge.dart';
import 'alarm_chime_generator.dart';

enum AlarmRingPhase {
  idle,
  nonVerbalPair1,
  nonVerbalPair2,
  speakingPresetMessage,
  twoSecondPause,
}

extension AlarmRingPhaseLabels on AlarmRingPhase {
  String statusLabel({required int spokenLoopCount}) {
    switch (this) {
      case AlarmRingPhase.idle:
        return 'Alarm idle';
      case AlarmRingPhase.nonVerbalPair1:
        return 'Ringing 2 non-verbal alarm sounds (1 of 2)…';
      case AlarmRingPhase.nonVerbalPair2:
        return 'Ringing 2 non-verbal alarm sounds (2 of 2)…';
      case AlarmRingPhase.speakingPresetMessage:
        return 'Speaking reminder aloud (Repetition #$spokenLoopCount)…';
      case AlarmRingPhase.twoSecondPause:
        return '2-second pause before next spoken reminder…';
    }
  }
}

/// Callback signature used for awaiting the 2-second inter-message silence
/// so unit tests can inspect exact durations while production remains
/// instantaneously cancellable when the user taps STOP ALARM.
typedef CancellablePauseScheduler = Future<void> Function(
  Duration duration,
  Future<void> cancellationSignal,
);

/// Deterministic state machine for Feature 2:
/// 1. Ring two non-verbal alarm sounds twice (`Pair 1/2` -> `Pair 2/2`).
/// 2. Speak the user's saved preset message aloud via the phone's speakers
///    in the language-personalized lifelike female voice.
/// 3. Wait an exact 2-second silence (`Duration(seconds: 2)`) between each
///    recurring spoken message on a loop until the user stops the alarm.
class AlarmSequencerController extends ChangeNotifier {
  AlarmSequencerController({
    VoicePlatformBridge? bridge,
    CancellablePauseScheduler? pauseScheduler,
  })  : _bridge = bridge ?? MethodChannelVoiceBridge(),
        _pauseScheduler = pauseScheduler ?? _defaultPauseScheduler;

  static const Duration interMessageSilence = Duration(seconds: 2);

  final VoicePlatformBridge _bridge;
  final CancellablePauseScheduler _pauseScheduler;

  AlarmRingPhase _phase = AlarmRingPhase.idle;
  int _spokenLoopCount = 0;
  String _activeAlarmMessage = PresetMessageModel.defaultEnglishCoffeeMessage;
  DetectedLanguage _activeAlarmLanguage = LanguageDetector.detect(
    PresetMessageModel.defaultEnglishCoffeeMessage,
  );
  VoiceSynthesisTier _activeAlarmVoiceTier =
      VoiceSynthesisTier.bundledKoreNeural;
  String? _errorBanner;
  String? _lastCompletedSummary;

  int _sessionToken = 0;
  Completer<void>? _cancelCompleter;

  AlarmRingPhase get phase => _phase;
  bool get isRinging => _phase != AlarmRingPhase.idle;
  int get spokenLoopCount => _spokenLoopCount;
  String get activeAlarmMessage => _activeAlarmMessage;
  DetectedLanguage get activeAlarmLanguage => _activeAlarmLanguage;
  VoiceSynthesisTier get activeAlarmVoiceTier => _activeAlarmVoiceTier;
  String? get errorBanner => _errorBanner;
  String? get lastCompletedSummary => _lastCompletedSummary;

  static Future<void> _defaultPauseScheduler(
    Duration duration,
    Future<void> cancellationSignal,
  ) async {
    final completer = Completer<void>();
    final timer = Timer(duration, () {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    unawaited(
      cancellationSignal.then((_) {
        timer.cancel();
        if (!completer.isCompleted) {
          completer.complete();
        }
      }),
    );
    await completer.future;
  }

  bool _isTokenActive(int token) => _sessionToken == token && isRinging;

  /// Starts the full Rousegrid wake-up alarm sequence for [presetMessage].
  ///
  /// Optional [maxSpokenLoopsForTesting] stops cleanly after N spoken loops in
  /// automated tests; in normal user operation (`null`), the alarm loops
  /// continuously until [stopAlarm] is tapped (or Feature 3's max time limit).
  Future<void> triggerAlarm({
    required String presetMessage,
    VoidCallback? onBeforeStart,
    int? maxSpokenLoopsForTesting,
  }) async {
    final validation = PresetMessageModel.validate(presetMessage);
    if (!validation.isValid) {
      _errorBanner =
          validation.errorMessage ??
          'Save a valid reminder message before starting the alarm.';
      notifyListeners();
      return;
    }

    // Cancel any previous session or voice preview cleanly before starting.
    await _stopInternal(recordSummary: false);
    onBeforeStart?.call();

    final normalizedMessage = validation.sanitizedMessage;
    final language = LanguageDetector.detect(normalizedMessage);
    final int token = ++_sessionToken;
    final cancelCompleter = Completer<void>();
    _cancelCompleter = cancelCompleter;

    _activeAlarmMessage = normalizedMessage;
    _activeAlarmLanguage = language;
    _spokenLoopCount = 0;
    _errorBanner = null;
    _lastCompletedSummary = null;
    _phase = AlarmRingPhase.nonVerbalPair1;
    notifyListeners();

    final twoSoundsPairWav =
        AlarmChimeGenerator.buildTwoNonVerbalSoundsPairWav();

    try {
      // 1. Ring two non-verbal alarm sounds — First time (1 of 2).
      await _bridge.playWavBytes(twoSoundsPairWav, waitForCompletion: true);
      if (!_isTokenActive(token)) return;

      // 2. Ring two non-verbal alarm sounds — Second time (2 of 2).
      _phase = AlarmRingPhase.nonVerbalPair2;
      notifyListeners();
      await _bridge.playWavBytes(twoSoundsPairWav, waitForCompletion: true);
      if (!_isTokenActive(token)) return;

      // 3. Loop: Speak preset message aloud -> 2 seconds silence -> repeat.
      while (_isTokenActive(token)) {
        _spokenLoopCount += 1;
        _phase = AlarmRingPhase.speakingPresetMessage;
        notifyListeners();

        await _speakSingleIterationAndWait(
          message: normalizedMessage,
          language: language,
        );
        if (!_isTokenActive(token)) return;

        if (maxSpokenLoopsForTesting != null &&
            _spokenLoopCount >= maxSpokenLoopsForTesting) {
          await stopAlarm();
          return;
        }

        _phase = AlarmRingPhase.twoSecondPause;
        notifyListeners();
        await _pauseScheduler(interMessageSilence, cancelCompleter.future);
        if (!_isTokenActive(token)) return;
      }
    } on PlatformException catch (e) {
      if (_sessionToken == token) {
        await _stopInternal(recordSummary: false);
        _errorBanner =
            'Alarm speaker output interrupted (${e.message ?? e.code}). '
            'Check speaker volume or audio permissions and trigger again.';
        notifyListeners();
      }
    } catch (_) {
      if (_sessionToken == token) {
        await _stopInternal(recordSummary: false);
        _errorBanner =
            'Alarm audio encountered an unexpected interruption. Tap Trigger Alarm to retry.';
        notifyListeners();
      }
    }
  }

  Future<void> _speakSingleIterationAndWait({
    required String message,
    required DetectedLanguage language,
  }) async {
    final bundledAsset = PresetMessageModel.bundledKoreAssetFor(message);
    if (bundledAsset != null) {
      _activeAlarmVoiceTier = VoiceSynthesisTier.bundledKoreNeural;
      await _bridge.playBundledAsset(bundledAsset, waitForCompletion: true);
      return;
    }

    final cacheFilename = PresetMessageModel.cacheFilenameFor(
      message: message,
      language: language,
    );
    if (await _bridge.hasCachedWav(cacheFilename)) {
      _activeAlarmVoiceTier = VoiceSynthesisTier.cachedKoreNeural;
      await _bridge.playCachedWav(cacheFilename, waitForCompletion: true);
      return;
    }

    _activeAlarmVoiceTier = VoiceSynthesisTier.onDeviceFemaleNeural;
    await _bridge.speakOnDeviceFemale(
      text: message,
      bcp47Tag: language.bcp47Tag,
      waitForCompletion: true,
    );
  }

  /// Immediately halts all non-verbal chimes, spoken voice playback, and
  /// pending 2-second loop timers.
  Future<void> stopAlarm() async {
    await _stopInternal(recordSummary: true);
  }

  Future<void> _stopInternal({required bool recordSummary}) async {
    final bool wasRinging = isRinging;
    final int completedLoops = _spokenLoopCount;
    _sessionToken += 1;
    _phase = AlarmRingPhase.idle;

    final completer = _cancelCompleter;
    _cancelCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }

    if (wasRinging) {
      try {
        await _bridge.stopPlayback();
      } catch (_) {
        // Safe to ignore when tearing down audio.
      }
      if (recordSummary) {
        _lastCompletedSummary = completedLoops > 0
            ? 'Alarm stopped after $completedLoops spoken reminder '
                '${completedLoops == 1 ? 'repetition' : 'repetitions'}.'
            : 'Alarm stopped during lead-in chime.';
      }
      notifyListeners();
    }
  }
}
