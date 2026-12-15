import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../voice/language_detector.dart';
import '../voice/preset_message_model.dart';
import '../voice/voice_bridge.dart';
import 'alarm_chime_generator.dart';
import 'alert_time_limit_model.dart';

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

/// Callback signature used for awaiting the 2-second inter-message silence.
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

/// Deterministic state machine for Feature 2 & Feature 3:
/// 1. Ring two non-verbal alarm sounds twice (`Pair 1/2` -> `Pair 2/2`).
/// 2. Speak the user's saved preset message aloud via the phone's speakers
///    in the language-personalized lifelike female voice.
/// 3. Wait an exact 2-second silence (`Duration(seconds: 2)`) between each
///    recurring spoken message on a loop until the user stops the alarm OR
///    the configured max alert time limit (default: 30 minutes) expires.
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

  final VoicePlatformBridge _bridge;
  final CancellablePauseScheduler _pauseScheduler;
  final MaxDurationTimerFactory _maxDurationTimerFactory;

  AlarmRingPhase _phase = AlarmRingPhase.idle;
  int _spokenLoopCount = 0;
  int _activeMaxAlertMinutes = AlertTimeLimitModel.defaultMinutes;
  int _remainingSeconds = AlertTimeLimitModel.defaultMinutes * 60;
  bool _stoppedByMaxTimeLimit = false;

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
  CancellableTimerHandle? _cutoffTimer;
  Timer? _countdownTicker;

  AlarmRingPhase get phase => _phase;
  bool get isRinging => _phase != AlarmRingPhase.idle;
  int get spokenLoopCount => _spokenLoopCount;
  int get activeMaxAlertMinutes => _activeMaxAlertMinutes;
  int get remainingSeconds => _remainingSeconds;
  bool get stoppedByMaxTimeLimit => _stoppedByMaxTimeLimit;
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

  static CancellableTimerHandle _defaultMaxDurationTimerFactory(
    Duration maxDuration,
    VoidCallback onTimeLimitReached,
  ) {
    return _DartTimerHandle(Timer(maxDuration, onTimeLimitReached));
  }

  bool _isTokenActive(int token) => _sessionToken == token && isRinging;

  /// Starts the full Rousegrid wake-up alarm sequence for [presetMessage],
  /// enforcing automatic audio cutoff after [maxAlertMinutes] (default: 30 mins).
  Future<void> triggerAlarm({
    required String presetMessage,
    int maxAlertMinutes = AlertTimeLimitModel.defaultMinutes,
    Duration? maxDurationOverrideForTesting,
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

    final clampedMinutes = maxAlertMinutes.clamp(
      AlertTimeLimitModel.minMinutes,
      AlertTimeLimitModel.maxMinutes,
    );
    final effectiveDuration =
        maxDurationOverrideForTesting ?? Duration(minutes: clampedMinutes);

    // Cancel any previous session or voice preview cleanly before starting.
    await _stopInternal(recordSummary: false, stoppedByTimeLimit: false);
    onBeforeStart?.call();

    final normalizedMessage = validation.sanitizedMessage;
    final language = LanguageDetector.detect(normalizedMessage);
    final int token = ++_sessionToken;
    final cancelCompleter = Completer<void>();
    _cancelCompleter = cancelCompleter;

    _activeAlarmMessage = normalizedMessage;
    _activeAlarmLanguage = language;
    _activeMaxAlertMinutes = clampedMinutes;
    _remainingSeconds = effectiveDuration.inSeconds;
    _stoppedByMaxTimeLimit = false;
    _spokenLoopCount = 0;
    _errorBanner = null;
    _lastCompletedSummary = null;
    _phase = AlarmRingPhase.nonVerbalPair1;

    // Schedule automatic audio alert cutoff at the configured max time limit.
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
  /// pending 2-second loop / max-duration cutoff timers.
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
    _sessionToken += 1;
    _phase = AlarmRingPhase.idle;

    _cutoffTimer?.cancel();
    _cutoffTimer = null;
    _countdownTicker?.cancel();
    _countdownTicker = null;

    final completer = _cancelCompleter;
    _cancelCompleter = null;
    if (wasRinging) {
      _stoppedByMaxTimeLimit = stoppedByTimeLimit;
      if (stoppedByTimeLimit) {
        _remainingSeconds = 0;
      }
      if (recordSummary) {
        if (stoppedByTimeLimit) {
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
      notifyListeners();
      try {
        await _bridge.stopPlayback();
      } catch (_) {
        // Safe to ignore when tearing down audio.
      }
    } else {
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
  }

  @override
  void dispose() {
    _cutoffTimer?.cancel();
    _countdownTicker?.cancel();
    final completer = _cancelCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
    super.dispose();
  }
}
