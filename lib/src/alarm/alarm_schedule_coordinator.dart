import 'dart:async';

import 'package:flutter/foundation.dart';

import '../features/preset_message/preset_message_controller.dart';
import 'alarm_sequencer_controller.dart';
import 'daily_alarm_schedule_model.dart';

/// Coordinates automatic daily firing of [AlarmSequencerController] when the
/// user's configured [DailyAlarmSchedule] reaches its target wake-up time.
class AlarmScheduleCoordinator extends ChangeNotifier {
  AlarmScheduleCoordinator({
    required this.presetController,
    required this.alarmController,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now {
    presetController.bridge.setNativeAlarmTriggerHandler(
      _handleNativeAlarmSignal,
    );
    presetController.addListener(_onPresetControllerChanged);
    _syncScheduleTimer();
    if (presetController.isInitialized) {
      _checkedInitialNativeTrigger = true;
      unawaited(_consumeNativeLaunchTrigger());
    }
  }

  final PresetMessageController presetController;
  final AlarmSequencerController alarmController;
  final DateTime Function() _nowProvider;

  DateTime? _nextScheduledTarget;
  Duration? _lastObservedUtcOffset;
  String? _lastFiredTargetKey;
  String? _lastAnnouncedCountdownLabel;
  String? _lastAnnouncedDateLabel;
  Timer? _exactTriggerTimer;
  Timer? _countdownTicker;
  bool _checkedInitialNativeTrigger = false;
  bool _isDisposed = false;

  DateTime? get nextScheduledTarget => _nextScheduledTarget;

  DateTime? get resolvedNextAlarmDateTime =>
      presetController.dailySchedule.resolveNextAlarmDateTime(
        _nowProvider(),
        scheduledTarget: _nextScheduledTarget,
      );

  String get nextAlarmDateLabel =>
      presetController.dailySchedule.formatNextAlarmDateLabel(
        _nowProvider(),
        scheduledTarget: _nextScheduledTarget,
      );

  String get countdownLabel {
    final schedule = presetController.dailySchedule;
    if (!schedule.isEnabled) {
      return 'Off — Toggle switch to arm daily wake-up alarm';
    }
    if (_nextScheduledTarget == null) {
      return 'Completed — Open Edit Calendar Event to schedule next alarm';
    }
    return 'Armed · ${DailyAlarmSchedule.formatTimeUntil(now: _nowProvider(), nextTrigger: _nextScheduledTarget!)}';
  }

  void _onPresetControllerChanged() {
    if (_isDisposed) return;
    if (presetController.focusDndStatus.isActive && alarmController.isRinging) {
      unawaited(
        alarmController.suppressActiveAlarmForFocusOrDnd(
          presetController.focusDndStatus,
        ),
      );
    }
    _syncScheduleTimer();
    if (!_checkedInitialNativeTrigger && presetController.isInitialized) {
      _checkedInitialNativeTrigger = true;
      unawaited(_consumeNativeLaunchTrigger());
    }
  }

  Future<void> _consumeNativeLaunchTrigger() async {
    if (_isDisposed) return;
    try {
      final pending =
          await presetController.bridge.consumePendingAlarmTrigger();
      if (pending && !_isDisposed) {
        await _handleNativeAlarmSignal();
      }
    } catch (_) {
      // Non-fatal in headless test environments.
    }
  }

  Future<void> _handleNativeAlarmSignal() async {
    if (_isDisposed) return;
    final now = _nowProvider();
    final minuteKey =
        '${now.year}-${now.month}-${now.day}-${now.hour}:${now.minute}';
    if (_lastFiredTargetKey != minuteKey && !alarmController.isRinging) {
      _lastFiredTargetKey = minuteKey;
      unawaited(
        alarmController.triggerAlarm(
          presetMessage: presetController.activeSavedMessage,
          presetMessages: presetController.activeAlarmMessages,
          maxAlertMinutes: presetController.maxAlertMinutes,
          outputMode: presetController.alarmOutputMode,
          onBeforeStart: presetController.markPreviewInterruptedByAlarm,
          silentSuppression: true,
        ),
      );
    }
    _syncScheduleTimer();
  }

  /// Re-evaluates due alarms and resynchronizes timers after OS sleep/wake
  /// or timezone/wall-clock changes (`AppLifecycleState.resumed`).
  void handleAppResumed() {
    if (_isDisposed) return;
    unawaited(_consumeNativeLaunchTrigger());
    checkAndFireIfDue();
    _syncScheduleTimer();
  }

  void _syncScheduleTimer() {
    if (_isDisposed) return;
    _cancelTimers();

    final schedule = presetController.dailySchedule;
    if (!schedule.isEnabled) {
      _nextScheduledTarget = null;
      _lastAnnouncedCountdownLabel = countdownLabel;
      _lastAnnouncedDateLabel = nextAlarmDateLabel;
      notifyListeners();
      return;
    }

    final now = _nowProvider();
    _lastObservedUtcOffset = now.timeZoneOffset;
    final target = schedule.nextOccurrenceOrNullAfter(now);
    _nextScheduledTarget = target;
    _lastAnnouncedCountdownLabel = countdownLabel;
    _lastAnnouncedDateLabel = nextAlarmDateLabel;
    if (target == null) {
      notifyListeners();
      return;
    }

    final delay = target.difference(now);
    _exactTriggerTimer = Timer(
      delay.isNegative ? Duration.zero : delay,
      _handleScheduledTargetReached,
    );

    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isDisposed) return;
      final tickNow = _nowProvider();
      if (_lastObservedUtcOffset != null &&
          tickNow.timeZoneOffset != _lastObservedUtcOffset) {
        _lastObservedUtcOffset = tickNow.timeZoneOffset;
        unawaited(presetController.refreshDeviceTimeZoneInfo());
        _syncScheduleTimer();
        return;
      }
      checkAndFireIfDue();
      final currentLabel = countdownLabel;
      final currentDateLabel = nextAlarmDateLabel;
      if (currentLabel != _lastAnnouncedCountdownLabel ||
          currentDateLabel != _lastAnnouncedDateLabel) {
        _lastAnnouncedCountdownLabel = currentLabel;
        _lastAnnouncedDateLabel = currentDateLabel;
        notifyListeners();
      }
    });

    notifyListeners();
  }

  /// Checks whether [_nextScheduledTarget] has arrived according to [_nowProvider]
  /// and triggers the full configured alarm sequence at most once per target date-minute.
  void checkAndFireIfDue() {
    if (_isDisposed) return;
    final schedule = presetController.dailySchedule;
    final target = _nextScheduledTarget;
    if (!schedule.isEnabled || target == null) return;

    final now = _nowProvider();
    if (!now.isBefore(target)) {
      _handleScheduledTargetReached();
    }
  }

  void _handleScheduledTargetReached() {
    if (_isDisposed) return;
    final schedule = presetController.dailySchedule;
    final target = _nextScheduledTarget;
    if (!schedule.isEnabled || target == null) return;

    final targetKey =
        '${target.year}-${target.month}-${target.day}-${target.hour}:${target.minute}';
    if (_lastFiredTargetKey != targetKey && !alarmController.isRinging) {
      _lastFiredTargetKey = targetKey;
      unawaited(
        alarmController.triggerAlarm(
          presetMessage: presetController.activeSavedMessage,
          presetMessages: presetController.activeAlarmMessages,
          maxAlertMinutes: presetController.maxAlertMinutes,
          outputMode: presetController.alarmOutputMode,
          onBeforeStart: presetController.markPreviewInterruptedByAlarm,
          silentSuppression: true,
        ),
      );
    }

    // Advance immediately to the next scheduled occurrence after `target` (or complete if one-time/bounded).
    final afterTarget = target.add(const Duration(seconds: 1));
    final now = _nowProvider();
    _lastObservedUtcOffset = now.timeZoneOffset;
    final baseline = now.isAfter(afterTarget) ? now : afterTarget;
    _cancelTimers();
    final nextTarget = schedule.nextOccurrenceOrNullAfter(baseline);
    _nextScheduledTarget = nextTarget;
    if (nextTarget == null) {
      _lastAnnouncedCountdownLabel = countdownLabel;
      _lastAnnouncedDateLabel = nextAlarmDateLabel;
      notifyListeners();
      return;
    }
    final nextDelay = nextTarget.difference(now);
    _exactTriggerTimer = Timer(
      nextDelay.isNegative ? const Duration(minutes: 1) : nextDelay,
      _handleScheduledTargetReached,
    );
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isDisposed) return;
      final tickNow = _nowProvider();
      if (_lastObservedUtcOffset != null &&
          tickNow.timeZoneOffset != _lastObservedUtcOffset) {
        _lastObservedUtcOffset = tickNow.timeZoneOffset;
        unawaited(presetController.refreshDeviceTimeZoneInfo());
        _syncScheduleTimer();
        return;
      }
      checkAndFireIfDue();
      final currentLabel = countdownLabel;
      final currentDateLabel = nextAlarmDateLabel;
      if (currentLabel != _lastAnnouncedCountdownLabel ||
          currentDateLabel != _lastAnnouncedDateLabel) {
        _lastAnnouncedCountdownLabel = currentLabel;
        _lastAnnouncedDateLabel = currentDateLabel;
        notifyListeners();
      }
    });
    _lastAnnouncedCountdownLabel = countdownLabel;
    _lastAnnouncedDateLabel = nextAlarmDateLabel;
    notifyListeners();
  }

  void _cancelTimers() {
    _exactTriggerTimer?.cancel();
    _exactTriggerTimer = null;
    _countdownTicker?.cancel();
    _countdownTicker = null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    presetController.bridge.setNativeAlarmTriggerHandler(null);
    presetController.removeListener(_onPresetControllerChanged);
    _cancelTimers();
    super.dispose();
  }
}
