import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/alarm/alarm_schedule_coordinator.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/alarm/focus_dnd_status.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_screen.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 12 of 14 — Focus Mode & Do Not Disturb Strict Alarm Suppression', () {
    test('maps platform-specific mode terminology across iOS, Android, macOS, Windows, and Linux', () {
      expect(
        FocusDndStatus.defaultModeLabelForPlatform(TargetPlatform.iOS),
        'Focus Mode',
      );
      expect(
        FocusDndStatus.defaultModeLabelForPlatform(TargetPlatform.android),
        'Do Not Disturb',
      );
      expect(
        FocusDndStatus.defaultModeLabelForPlatform(TargetPlatform.macOS),
        'Do Not Disturb',
      );
      expect(
        FocusDndStatus.defaultModeLabelForPlatform(TargetPlatform.windows),
        'Do Not Disturb',
      );
      expect(
        FocusDndStatus.defaultModeLabelForPlatform(TargetPlatform.linux),
        'Do Not Disturb',
      );
    });

    test('scheduled wake-up alarm does NOT sound, does NOT vibrate, and shows NO pop-up when Do Not Disturb / Focus Mode is ON, while rolling forward to next day', () async {
      final bridge = FakeVoicePlatformBridge()
        ..simulatedFocusDndStatus = const FocusDndStatus(
          isActive: true,
          modeLabel: 'Do Not Disturb',
        );

      DateTime fakeNow = DateTime(2026, 12, 16, 6, 59, 45);
      final presetCtrl = PresetMessageController(bridge: bridge);
      await presetCtrl.initialize();
      await presetCtrl.setAlarmOutputMode(AlarmOutputMode.audibleAndVibration);
      await presetCtrl.updateDailyAlarmSchedule(
        hour: 7,
        minute: 0,
        isEnabled: true,
      );

      final alarmCtrl = AlarmSequencerController(bridge: bridge);
      final coordinator = AlarmScheduleCoordinator(
        presetController: presetCtrl,
        alarmController: alarmCtrl,
        nowProvider: () => fakeNow,
      );

      // Scheduled alarm time arrives at 07:00:00 while Do Not Disturb is ON.
      fakeNow = DateTime(2026, 12, 16, 7, 0, 0);
      coordinator.checkAndFireIfDue();
      await Future<void>.delayed(Duration.zero);

      expect(alarmCtrl.isRinging, isFalse);
      expect(alarmCtrl.suppressedByFocusOrDnd, isTrue);
      expect(bridge.playedWavBytesCount, 0);
      expect(bridge.lastPlayedBundledAsset, isNull);
      expect(bridge.lastOnDeviceText, isNull);
      expect(bridge.vibrationPulseCalls, 0);
      // Silent scheduled suppression leaves no pop-up banner text.
      expect(alarmCtrl.lastCompletedSummary, isNull);
      // Next day's 07:00 occurrence remains scheduled cleanly.
      expect(coordinator.nextScheduledTarget, DateTime(2026, 12, 17, 7, 0));

      // Next morning (Dec 17 07:00) Do Not Disturb is turned OFF -> alarm rings normally!
      final playGate = Completer<void>();
      bridge.onPlayHook = () => playGate.future;
      bridge.emitSimulatedFocusOrDndChange(
        const FocusDndStatus(isActive: false, modeLabel: 'Do Not Disturb'),
      );
      fakeNow = DateTime(2026, 12, 17, 7, 0, 0);
      coordinator.checkAndFireIfDue();
      await Future<void>.delayed(Duration.zero);

      expect(alarmCtrl.isRinging, isTrue);
      expect(alarmCtrl.suppressedByFocusOrDnd, isFalse);

      await alarmCtrl.stopAlarm();
      playGate.complete();
      await presetCtrl.updateDailyAlarmSchedule(isEnabled: false);
      coordinator.dispose();
      alarmCtrl.dispose();
      presetCtrl.dispose();
    });

    testWidgets(
      'suppresses manual alarm trigger when Focus Mode is ON and immediately stops active ringing alarm if Do Not Disturb turns ON mid-alarm',
      (WidgetTester tester) async {
        final bridge = FakeVoicePlatformBridge()
          ..simulatedFocusDndStatus = const FocusDndStatus(
            isActive: true,
            modeLabel: 'Focus Mode',
          );
        final controller = PresetMessageController(bridge: bridge);
        await controller.initialize();
        await controller.setAlarmOutputMode(
          AlarmOutputMode.audibleAndVibration,
        );
        final alarmController = AlarmSequencerController(bridge: bridge);

        await tester.pumpWidget(
          MaterialApp(
            home: PresetMessageScreen(
              controller: controller,
              alarmController: alarmController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Focus Mode is ON — alarm will not sound'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('idle_alarm_sequencer_card')), findsNothing);
        expect(find.text('Trigger Wake-Up Alarm Now'), findsNothing);

        // Attempt to trigger alarm while Focus Mode is ON -> zero audio, zero vibration, no ringing pop-up card.
        await alarmController.triggerAlarm(
          presetMessage: controller.activeSavedMessage,
          presetMessages: controller.activeAlarmMessages,
          maxAlertMinutes: controller.maxAlertMinutes,
          outputMode: controller.alarmOutputMode,
        );
        await tester.pump();
        await tester.pump();

        expect(
          find.byKey(const Key('active_alarm_ringing_card')),
          findsNothing,
        );
        expect(bridge.playedWavBytesCount, 0);
        expect(bridge.vibrationPulseCalls, 0);
        expect(
          alarmController.lastCompletedSummary,
          contains('Alarm suppressed because Focus Mode is turned on'),
        );

        // Now turn Focus Mode OFF and trigger alarm -> rings normally.
        final playGate = Completer<void>();
        bridge.onPlayHook = () => playGate.future;
        bridge.emitSimulatedFocusOrDndChange(
          const FocusDndStatus(isActive: false, modeLabel: 'Do Not Disturb'),
        );
        await tester.pump();

        unawaited(
          alarmController.triggerAlarm(
            presetMessage: controller.activeSavedMessage,
            presetMessages: controller.activeAlarmMessages,
            maxAlertMinutes: controller.maxAlertMinutes,
            outputMode: controller.alarmOutputMode,
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(
          find.byKey(const Key('active_alarm_ringing_card')),
          findsOneWidget,
        );

        // Turn Do Not Disturb ON mid-ring -> active ringing pop-up, sound, and vibration immediately stop!
        final stopCallsBefore = bridge.stopCalls;
        bridge.emitSimulatedFocusOrDndChange(
          const FocusDndStatus(isActive: true, modeLabel: 'Do Not Disturb'),
        );
        playGate.complete();
        await tester.pump();
        await tester.pump();

        expect(
          find.byKey(const Key('active_alarm_ringing_card')),
          findsNothing,
        );
        expect(bridge.stopCalls, greaterThan(stopCallsBefore));
        alarmController.dispose();
        controller.dispose();
      },
    );
  });
}
