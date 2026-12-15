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
    presetController.addListener(_syncScheduleTimer);
    _syncScheduleTimer();
  }

  final PresetMessageController presetController;
  final AlarmSequencerController alarmController;
  final DateTime Function() _nowProvider;

  DateTime? _nextScheduledTarget;
  String? _lastFiredTargetKey;
  Timer? _exactTriggerTimer;
  Timer? _countdownTicker;
  bool _isDisposed = false;

  DateTime? get nextScheduledTarget => _nextScheduledTarget;

  String get countdownLabel {
    final schedule = presetController.dailySchedule;
    if (!schedule.isEnabled || _nextScheduledTarget == null) {
      return 'Off — Toggle switch to arm daily wake-up alarm';
    }
    return 'Armed · ${DailyAlarmSchedule.formatTimeUntil(now: _nowProvider(), nextTrigger: _nextScheduledTarget!)}';
  }

  void _syncScheduleTimer() {
    if (_isDisposed) return;
    _cancelTimers();

    final schedule = presetController.dailySchedule;
    if (!schedule.isEnabled) {
      _nextScheduledTarget = null;
      notifyListeners();
      return;
    }

    final now = _nowProvider();
    final target = schedule.nextTriggerAfter(now);
    _nextScheduledTarget = target;

    final delay = target.difference(now);
    _exactTriggerTimer = Timer(
      delay.isNegative ? Duration.zero : delay,
      _handleScheduledTargetReached,
    );

    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isDisposed) return;
      checkAndFireIfDue();
      notifyListeners();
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
          presetMessage: presetController.savedMessage,
          maxAlertMinutes: presetController.maxAlertMinutes,
          outputMode: presetController.alarmOutputMode,
          onBeforeStart: presetController.markPreviewInterruptedByAlarm,
        ),
      );
    }

    // Advance immediately to the next daily occurrence after `target`.
    final afterTarget = target.add(const Duration(seconds: 1));
    final now = _nowProvider();
    final baseline = now.isAfter(afterTarget) ? now : afterTarget;
    _cancelTimers();
    final nextTarget = schedule.nextTriggerAfter(baseline);
    _nextScheduledTarget = nextTarget;
    final nextDelay = nextTarget.difference(now);
    _exactTriggerTimer = Timer(
      nextDelay.isNegative ? const Duration(minutes: 1) : nextDelay,
      _handleScheduledTargetReached,
    );
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isDisposed) return;
      checkAndFireIfDue();
      notifyListeners();
    });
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
    presetController.removeListener(_syncScheduleTimer);
    _cancelTimers();
    super.dispose();
  }
}
