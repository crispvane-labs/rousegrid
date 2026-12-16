import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../voice/language_detector.dart';
import '../voice/preset_message_model.dart';
import '../voice/voice_bridge.dart';
import 'alarm_chime_generator.dart';
import 'alarm_output_mode.dart';
import 'alert_time_limit_model.dart';
import 'focus_dnd_status.dart';

enum AlarmRingPhase {
  idle,
  nonVerbalPair1,
  nonVerbalPair2,
  postChimePause,
  speakingPresetMessage,
  twoSecondPause,
}

extension AlarmRingPhaseLabels on AlarmRingPhase {
  String statusLabel({
    required int spokenLoopCount,
    AlarmOutputMode outputMode = AlarmOutputMode.audibleOnly,
  }) {
    if (this == AlarmRingPhase.idle) {
      return 'Alarm idle';
    }
    if (outputMode == AlarmOutputMode.vibrationOnly) {
      switch (this) {
        case AlarmRingPhase.idle:
          return 'Alarm idle';
        case AlarmRingPhase.nonVerbalPair1:
          return 'Alarm vibration pulse (1 of 2 · Silent speaker)…';
        case AlarmRingPhase.nonVerbalPair2:
          return 'Alarm vibration pulse (2 of 2 · Silent speaker)…';
        case AlarmRingPhase.postChimePause:
          return '2-second silence pause before reminder pulse…';
        case AlarmRingPhase.speakingPresetMessage:
          return 'Vibrating reminder alert (Cycle #$spokenLoopCount · Silent)…';
        case AlarmRingPhase.twoSecondPause:
          return '2-second silence pause before next alarm cycle…';
      }
    }
    if (outputMode == AlarmOutputMode.audibleAndVibration) {
      switch (this) {
        case AlarmRingPhase.idle:
          return 'Alarm idle';
        case AlarmRingPhase.nonVerbalPair1:
          return 'Ringing 2 non-verbal alarm sounds + vibration (1 of 2)…';
        case AlarmRingPhase.nonVerbalPair2:
          return 'Ringing 2 non-verbal alarm sounds + vibration (2 of 2)…';
        case AlarmRingPhase.postChimePause:
          return '2-second silence pause before spoken reminder…';
        case AlarmRingPhase.speakingPresetMessage:
          return 'Speaking reminder aloud (Repetition #$spokenLoopCount)…';
        case AlarmRingPhase.twoSecondPause:
          return '2-second silence pause before next alarm chimes…';
      }
    }
    switch (this) {
      case AlarmRingPhase.idle:
        return 'Alarm idle';
      case AlarmRingPhase.nonVerbalPair1:
        return 'Ringing 2 non-verbal alarm sounds (1 of 2)…';
      case AlarmRingPhase.nonVerbalPair2:
        return 'Ringing 2 non-verbal alarm sounds (2 of 2)…';
      case AlarmRingPhase.postChimePause:
        return '2-second silence pause before spoken reminder…';
      case AlarmRingPhase.speakingPresetMessage:
        return 'Speaking reminder aloud (Repetition #$spokenLoopCount)…';
      case AlarmRingPhase.twoSecondPause:
        return '2-second silence pause before next alarm chimes…';
    }
  }
}

/// Callback signature used for awaiting the 2-second inter-message silence
/// and vibration-only cadence intervals.
typedef CancellablePauseScheduler = Future<void> Function(
  Duration duration,
  Future<void> cancellationSignal,
);

/// Cancellable handle for the maximum alert duration cutoff timer.
abstract class CancellableTimerHandle {
  void cancel();
}

class _DartTimerHandle implements CancellableTimerHandle {
  _DartTimerHandle(this._timer);
  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}

typedef MaxDurationTimerFactory = CancellableTimerHandle Function(
  Duration maxDuration,
  VoidCallback onTimeLimitReached,
);

/// Deterministic state machine for Features 2, 3 & 4:
/// - Supports `Audible Only`, `Audible + Vibration`, and `Vibration Only` (`0 dB` audio).
/// - Rings two non-verbal alarm sounds twice (and/or lead-in vibration pulses),
///   loops the personalized female spoken preset message (and/or vibration pulses)
///   with an exact 2-second silence pause between iterations, and enforces both
///   manual STOP ALARM and automatic cutoff at `maxAlertMinutes` (default 30 mins).
class AlarmSequencerController extends ChangeNotifier {
  AlarmSequencerController({
    VoicePlatformBridge? bridge,
    CancellablePauseScheduler? pauseScheduler,
    MaxDurationTimerFactory? maxDurationTimerFactory,
  })  : _bridge = bridge ?? MethodChannelVoiceBridge(),
        _pauseScheduler = pauseScheduler ?? _defaultPauseScheduler,
        _maxDurationTimerFactory =
            maxDurationTimerFactory ?? _defaultMaxDurationTimerFactory;

  static const Duration interMessageSilence = Duration(seconds: 2);
  static const Duration interEntryBreathPause = Duration(milliseconds: 350);
  static const Duration vibrationOnlyBeatDuration =
      Duration(milliseconds: 800);

  final VoicePlatformBridge _bridge;
  final CancellablePauseScheduler _pauseScheduler;
  final MaxDurationTimerFactory _maxDurationTimerFactory;

  AlarmRingPhase _phase = AlarmRingPhase.idle;
  AlarmOutputMode _activeOutputMode = AlarmOutputMode.audibleOnly;
  int _spokenLoopCount = 0;
  int _vibrationPulseCount = 0;
  int _activeMaxAlertMinutes = AlertTimeLimitModel.defaultMinutes;
  int _remainingSeconds = AlertTimeLimitModel.defaultMinutes * 60;
  bool _stoppedByMaxTimeLimit = false;
  bool _suppressedByFocusOrDnd = false;

  String _activeAlarmMessage = PresetMessageModel.defaultEnglishCoffeeMessage;
  List<String> _activeAlarmMessages = const <String>[
    PresetMessageModel.defaultEnglishCoffeeMessage,
  ];
  DetectedLanguage _activeAlarmLanguage = LanguageDetector.detect(
    PresetMessageModel.defaultEnglishCoffeeMessage,
  );
  VoiceSynthesisTier _activeAlarmVoiceTier =
      VoiceSynthesisTier.bundledKoreNeural;
  String? _errorBanner;
  String? _lastCompletedSummary;

  int _sessionToken = 0;
  int _triggerTicket = 0;
  bool _isDisposed = false;
  Completer<void>? _activePauseCancelCompleter;
  CancellableTimerHandle? _cutoffTimer;
  Timer? _countdownTicker;

  AlarmRingPhase get phase => _phase;
  AlarmOutputMode get activeOutputMode => _activeOutputMode;
  bool get isRinging => _phase != AlarmRingPhase.idle;
  int get spokenLoopCount => _spokenLoopCount;
  int get vibrationPulseCount => _vibrationPulseCount;
  int get activeMaxAlertMinutes => _activeMaxAlertMinutes;
  int get remainingSeconds => _remainingSeconds;
  bool get stoppedByMaxTimeLimit => _stoppedByMaxTimeLimit;
  bool get suppressedByFocusOrDnd => _suppressedByFocusOrDnd;
  String get activeAlarmMessage => _activeAlarmMessage;
  List<String> get activeAlarmMessages => _activeAlarmMessages;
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

  static CancellableTimerHandle _defaultMaxDurationTimerFactory(
    Duration maxDuration,
    VoidCallback onTimeLimitReached,
  ) {
    return _DartTimerHandle(Timer(maxDuration, onTimeLimitReached));
  }

  bool _isTokenActive(int token) =>
      !_isDisposed && _sessionToken == token && isRinging;

  Future<void> _awaitCancellableStep(Duration duration, int token) async {
    if (!_isTokenActive(token)) return;
    final stepCancel = Completer<void>();
    _activePauseCancelCompleter = stepCancel;
    try {
      await _pauseScheduler(duration, stepCancel.future);
    } finally {
      if (identical(_activePauseCancelCompleter, stepCancel)) {
        _activePauseCancelCompleter = null;
      }
    }
  }

  Future<void> _emitVibrationPulseIfEnabled({int? durationMs}) async {
    if (!_activeOutputMode.triggersVibration) return;
    _vibrationPulseCount += 1;
    notifyListeners();
    try {
      await _bridge.triggerVibrationPulse(durationMs: durationMs);
    } catch (_) {
      // Devices without a physical vibration motor degrade gracefully without crashing.
    }
  }

  /// Plays one individual audible alarm tone, pairing it simultaneously with
  /// **1 single vibration** at the exact same time when
  /// [AlarmOutputMode.audibleAndVibration] is active (`1 vibration per tone`).
  Future<void> _playSingleAudibleTone({
    required Uint8List toneWav,
    required int toneDurationMs,
    required int token,
  }) async {
    if (!_isTokenActive(token)) return;
    if (_activeOutputMode == AlarmOutputMode.audibleAndVibration) {
      final vibFuture = _emitVibrationPulseIfEnabled(
        durationMs: toneDurationMs,
      );
      final audioFuture = _bridge.playWavBytes(
        toneWav,
        waitForCompletion: true,
      );
      await Future.wait<void>(<Future<void>>[vibFuture, audioFuture]);
    } else {
      await _bridge.playWavBytes(toneWav, waitForCompletion: true);
    }
  }

  /// Starts the Rousegrid wake-up alarm sequence for [presetMessage] (or an
  /// ordered list of [presetMessages]) using [outputMode] (`Audible Only`,
  /// `Audible + Vibration`, or `Vibration Only`) and automatic cutoff after
  /// [maxAlertMinutes] (default: 30 mins).
  Future<void> triggerAlarm({
    String? presetMessage,
    List<String>? presetMessages,
    int maxAlertMinutes = AlertTimeLimitModel.defaultMinutes,
    AlarmOutputMode outputMode = AlarmOutputMode.audibleOnly,
    Duration? maxDurationOverrideForTesting,
    VoidCallback? onBeforeStart,
    int? maxSpokenLoopsForTesting,
    bool silentSuppression = false,
  }) async {
    final candidateList = (presetMessages != null && presetMessages.isNotEmpty)
        ? presetMessages
        : <String>[presetMessage ?? ''];
    final normalizedMessages = <String>[];
    for (int i = 0; i < candidateList.length; i++) {
      final validation = PresetMessageModel.validate(
        candidateList[i],
        isAdditionalEntry: i > 0,
      );
      if (!validation.isValid) {
        _errorBanner =
            validation.errorMessage ??
            'Save a valid reminder message before starting the alarm.';
        notifyListeners();
        return;
      }
      normalizedMessages.add(validation.sanitizedMessage);
    }

    final clampedMinutes = maxAlertMinutes.clamp(
      AlertTimeLimitModel.minMinutes,
      AlertTimeLimitModel.maxMinutes,
    );
    final effectiveDuration =
        maxDurationOverrideForTesting ?? Duration(minutes: clampedMinutes);

    // Serialize concurrent manual + scheduled triggers and cancel any prior session.
    final int myTicket = ++_triggerTicket;
    await _stopInternal(recordSummary: false, stoppedByTimeLimit: false);
    if (_isDisposed || _triggerTicket != myTicket) {
      return;
    }

    // Feature 12: Enforce strict Focus Mode / Do Not Disturb suppression limit
    // (no sound, no vibration, no visual notification or ringing pop-up).
    try {
      final focusDnd = await _bridge.getFocusOrDndStatus();
      if (_isDisposed || _triggerTicket != myTicket) {
        return;
      }
      if (focusDnd.isActive) {
        _suppressedByFocusOrDnd = true;
        _errorBanner = null;
        if (!silentSuppression) {
          _lastCompletedSummary =
              'Alarm suppressed because ${focusDnd.modeLabel} is turned on '
              '(no sound, no vibration, no notification pop-up).';
        }
        notifyListeners();
        return;
      }
    } catch (_) {
      // Non-fatal in headless test environments.
    }

    onBeforeStart?.call();

    final normalizedMessage = normalizedMessages.first;
    final language = LanguageDetector.detect(normalizedMessage);
    final int token = ++_sessionToken;

    _cutoffTimer?.cancel();
    _countdownTicker?.cancel();

    _activeAlarmMessages = List<String>.unmodifiable(normalizedMessages);
    _activeAlarmMessage = normalizedMessage;
    _activeAlarmLanguage = language;
    _activeOutputMode = outputMode;
    _activeMaxAlertMinutes = clampedMinutes;
    _remainingSeconds = effectiveDuration.inSeconds;
    _stoppedByMaxTimeLimit = false;
    _suppressedByFocusOrDnd = false;
    _spokenLoopCount = 0;
    _vibrationPulseCount = 0;
    _errorBanner = null;
    _lastCompletedSummary = null;
    _phase = AlarmRingPhase.nonVerbalPair1;

    // Schedule automatic alert cutoff at the configured max time limit.
    _cutoffTimer = _maxDurationTimerFactory(effectiveDuration, () {
      if (_isTokenActive(token)) {
        unawaited(
          _stopInternal(recordSummary: true, stoppedByTimeLimit: true),
        );
      }
    });

    final deadline = DateTime.now().add(effectiveDuration);
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (ticker) {
      if (!_isTokenActive(token)) {
        ticker.cancel();
        return;
      }
      final secsLeft = deadline.difference(DateTime.now()).inSeconds;
      _remainingSeconds = secsLeft > 0 ? secsLeft : 0;
      notifyListeners();
    });

    notifyListeners();

    final Uint8List? firstToneWav = outputMode.playsAudio
        ? AlarmChimeGenerator.buildFirstNonVerbalToneWav()
        : null;
    final Uint8List? secondToneWav = outputMode.playsAudio
        ? AlarmChimeGenerator.buildSecondNonVerbalToneWav()
        : null;

    try {
      // Repeating cycle until stopped manually or by maxAlertMinutes:
      // 1) Ring 2 non-verbal alarm sounds twice (Tone 1, Tone 2, then Tone 1, Tone 2)
      //    - In Audible + Vibration: each individual audible alarm tone is
      //      paired with 1 simultaneous vibration (1 vibration per tone).
      // 2) 2-second silence pause
      // 3) Speak saved preset message aloud
      // 4) 2-second silence pause
      // -> repeat cycle continuously with the exact same 1-vibration-per-tone rule.
      while (_isTokenActive(token)) {
        // Step 1a: 2 non-verbal alarm sounds — First time (1 of 2).
        _phase = AlarmRingPhase.nonVerbalPair1;
        notifyListeners();
        if (outputMode.playsAudio &&
            firstToneWav != null &&
            secondToneWav != null) {
          await _playSingleAudibleTone(
            toneWav: firstToneWav,
            toneDurationMs: AlarmChimeGenerator.toneADurationMs,
            token: token,
          );
          if (!_isTokenActive(token)) return;
          await _playSingleAudibleTone(
            toneWav: secondToneWav,
            toneDurationMs: AlarmChimeGenerator.toneBDurationMs,
            token: token,
          );
        } else {
          await _emitVibrationPulseIfEnabled(
            durationMs: AlarmChimeGenerator.toneADurationMs,
          );
          if (!_isTokenActive(token)) return;
          await _awaitCancellableStep(vibrationOnlyBeatDuration, token);
        }
        if (!_isTokenActive(token)) return;

        // Step 1b: 2 non-verbal alarm sounds — Second time (2 of 2).
        _phase = AlarmRingPhase.nonVerbalPair2;
        notifyListeners();
        if (outputMode.playsAudio &&
            firstToneWav != null &&
            secondToneWav != null) {
          await _playSingleAudibleTone(
            toneWav: firstToneWav,
            toneDurationMs: AlarmChimeGenerator.toneADurationMs,
            token: token,
          );
          if (!_isTokenActive(token)) return;
          await _playSingleAudibleTone(
            toneWav: secondToneWav,
            toneDurationMs: AlarmChimeGenerator.toneBDurationMs,
            token: token,
          );
        } else {
          await _emitVibrationPulseIfEnabled(
            durationMs: AlarmChimeGenerator.toneBDurationMs,
          );
          if (!_isTokenActive(token)) return;
          await _awaitCancellableStep(vibrationOnlyBeatDuration, token);
        }
        if (!_isTokenActive(token)) return;

        // Step 2: 2-second silence pause after ringing the 2 non-verbal sounds twice.
        _phase = AlarmRingPhase.postChimePause;
        notifyListeners();
        await _awaitCancellableStep(interMessageSilence, token);
        if (!_isTokenActive(token)) return;

        // Step 3: Speak saved preset message(s) aloud (or silent vibration pulse in Vibration Only).
        _spokenLoopCount += 1;
        _phase = AlarmRingPhase.speakingPresetMessage;
        notifyListeners();

        if (outputMode.playsAudio) {
          for (int i = 0; i < normalizedMessages.length; i++) {
            if (!_isTokenActive(token)) return;
            final entryMsg = normalizedMessages[i];
            final entryLang = LanguageDetector.detect(entryMsg);
            if (_activeAlarmMessage != entryMsg ||
                _activeAlarmLanguage.bcp47Tag != entryLang.bcp47Tag) {
              _activeAlarmMessage = entryMsg;
              _activeAlarmLanguage = entryLang;
              notifyListeners();
            }
            await _speakSingleIterationAndWait(
              message: entryMsg,
              language: entryLang,
            );
            if (!_isTokenActive(token)) return;
            if (i + 1 < normalizedMessages.length) {
              await _awaitCancellableStep(interEntryBreathPause, token);
              if (!_isTokenActive(token)) return;
            }
          }
        } else {
          await _emitVibrationPulseIfEnabled(
            durationMs: AlarmChimeGenerator.toneBDurationMs,
          );
          if (!_isTokenActive(token)) return;
          await _awaitCancellableStep(vibrationOnlyBeatDuration, token);
        }
        if (!_isTokenActive(token)) return;

        if (maxSpokenLoopsForTesting != null &&
            _spokenLoopCount >= maxSpokenLoopsForTesting) {
          await stopAlarm();
          return;
        }

        // Step 4: 2-second silence pause before repeating the 2x2 non-verbal alarm sounds.
        _phase = AlarmRingPhase.twoSecondPause;
        notifyListeners();
        await _awaitCancellableStep(interMessageSilence, token);
        if (!_isTokenActive(token)) return;
      }
    } on PlatformException catch (e) {
      if (_sessionToken == token) {
        await _stopInternal(recordSummary: false, stoppedByTimeLimit: false);
        _errorBanner =
            'Alarm speaker output interrupted (${e.message ?? e.code}). '
            'Check speaker volume or audio permissions and trigger again.';
        notifyListeners();
      }
    } catch (_) {
      if (_sessionToken == token) {
        await _stopInternal(recordSummary: false, stoppedByTimeLimit: false);
        _errorBanner =
            'Alarm encountered an unexpected interruption. Tap Trigger Alarm to retry.';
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

  /// Immediately halts all non-verbal chimes, spoken voice playback, vibration
  /// waveforms, and pending 2-second loop / max-duration cutoff timers.
  Future<void> stopAlarm() async {
    await _stopInternal(recordSummary: true, stoppedByTimeLimit: false);
  }

  Future<void> _stopInternal({
    required bool recordSummary,
    required bool stoppedByTimeLimit,
  }) async {
    final bool wasRinging = isRinging;
    final int completedLoops = _spokenLoopCount;
    final int configuredLimit = _activeMaxAlertMinutes;
    final AlarmOutputMode modeAtStop = _activeOutputMode;
    _sessionToken += 1;
    _phase = AlarmRingPhase.idle;

    _cutoffTimer?.cancel();
    _cutoffTimer = null;
    _countdownTicker?.cancel();
    _countdownTicker = null;

    final completer = _activePauseCancelCompleter;
    _activePauseCancelCompleter = null;

    if (wasRinging) {
      _stoppedByMaxTimeLimit = stoppedByTimeLimit;
      if (stoppedByTimeLimit) {
        _remainingSeconds = 0;
      }
      if (recordSummary) {
        if (modeAtStop == AlarmOutputMode.vibrationOnly) {
          if (stoppedByTimeLimit) {
            _lastCompletedSummary =
                'Vibration-only alert automatically stopped after reaching the '
                '$configuredLimit-minute max time limit.';
          } else {
            _lastCompletedSummary = completedLoops > 0
                ? 'Vibration-only alarm stopped after $completedLoops vibration '
                    '${completedLoops == 1 ? 'cycle' : 'cycles'}.'
                : 'Vibration-only alarm stopped during lead-in pulse.';
          }
        } else if (stoppedByTimeLimit) {
          _lastCompletedSummary =
              'Audio alert automatically stopped after reaching the '
              '$configuredLimit-minute max time limit.';
        } else {
          _lastCompletedSummary = completedLoops > 0
              ? 'Alarm stopped after $completedLoops spoken reminder '
                  '${completedLoops == 1 ? 'repetition' : 'repetitions'}.'
              : 'Alarm stopped during lead-in chime.';
        }
      }
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
      if (!_isDisposed) {
        notifyListeners();
      }

      if (modeAtStop.triggersVibration) {
        try {
          await _bridge.stopVibration();
        } catch (_) {
          // Safe to ignore when tearing down vibration.
        }
      }
      if (modeAtStop.playsAudio) {
        try {
          await _bridge.stopPlayback();
        } catch (_) {
          // Safe to ignore when tearing down audio.
        }
      }
    } else {
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  /// Immediately stops and suppresses any active ringing alarm when OS Focus Mode
  /// or `'Do Not Disturb'` is turned on while an alarm is in progress.
  Future<void> suppressActiveAlarmForFocusOrDnd(FocusDndStatus status) async {
    if (!status.isActive) return;
    _suppressedByFocusOrDnd = true;
    if (!isRinging) {
      if (!_isDisposed) notifyListeners();
      return;
    }
    await _stopInternal(recordSummary: false, stoppedByTimeLimit: false);
    _suppressedByFocusOrDnd = true;
    _lastCompletedSummary = null;
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    final bool wasRinging = isRinging;
    final AlarmOutputMode modeAtDispose = _activeOutputMode;
    _isDisposed = true;
    _triggerTicket += 1;
    _sessionToken += 1;
    _phase = AlarmRingPhase.idle;
    _cutoffTimer?.cancel();
    _cutoffTimer = null;
    _countdownTicker?.cancel();
    _countdownTicker = null;
    final completer = _activePauseCancelCompleter;
    _activePauseCancelCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    if (wasRinging) {
      if (modeAtDispose.triggersVibration) {
        unawaited(_bridge.stopVibration().catchError((_) {}));
      }
      if (modeAtDispose.playsAudio) {
        unawaited(_bridge.stopPlayback().catchError((_) {}));
      }
    }
    super.dispose();
  }
}
