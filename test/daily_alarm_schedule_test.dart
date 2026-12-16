import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/alarm/alarm_schedule_coordinator.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/alarm/daily_alarm_schedule_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('DailyAlarmSchedule formatting, rollover & JSON resilience', () {
    test('formats 12h HH:mm AM/PM single-time labels and validates bounds', () {
      const def = DailyAlarmSchedule();
      expect(def.combinedTimeLabel, '07:00 AM');
      expect(def.isEnabled, isFalse);

      expect(
        const DailyAlarmSchedule(hour: 0, minute: 5).combinedTimeLabel,
        '12:05 AM',
      );
      expect(
        const DailyAlarmSchedule(hour: 12, minute: 30).combinedTimeLabel,
        '12:30 PM',
      );
      expect(
        const DailyAlarmSchedule(hour: 18, minute: 45).combinedTimeLabel,
        '06:45 PM',
      );

      expect(DailyAlarmSchedule.isValidTime(-1, 0), isFalse);
      expect(DailyAlarmSchedule.isValidTime(24, 0), isFalse);
      expect(DailyAlarmSchedule.isValidTime(7, 60), isFalse);
      expect(DailyAlarmSchedule.isValidTime(23, 59), isTrue);
    });

    test('computes today vs tomorrow rollover including month/year boundary', () {
      const sched = DailyAlarmSchedule(hour: 7, minute: 0, isEnabled: true);
      final before7 = DateTime(2026, 12, 31, 6, 45, 0);
      expect(
        sched.nextTriggerAfter(before7),
        DateTime(2026, 12, 31, 7, 0),
      );

      final after7 = DateTime(2026, 12, 31, 7, 0, 1);
      expect(
        sched.nextTriggerAfter(after7),
        DateTime(2027, 1, 1, 7, 0),
      );

      expect(
        DailyAlarmSchedule.fromStorageJson('corrupted_json'),
        const DailyAlarmSchedule(),
      );
    });
  });

  group('AlarmScheduleCoordinator automatic trigger & denied permission handling', () {
    test('automatically triggers configured alarm once when scheduled time arrives and rolls over to next day', () async {
      final bridge = FakeVoicePlatformBridge();
      final playGate = Completer<void>();
      bridge.onPlayHook = () => playGate.future;

      DateTime fakeNow = DateTime(2026, 12, 15, 6, 59, 30);

      final presetCtrl = PresetMessageController(bridge: bridge);
      await presetCtrl.initialize();
      await presetCtrl.setAlarmOutputMode(AlarmOutputMode.audibleAndVibration);
      await presetCtrl.setMaxAlertMinutes(20);

      final alarmCtrl = AlarmSequencerController(bridge: bridge);
      final coordinator = AlarmScheduleCoordinator(
        presetController: presetCtrl,
        alarmController: alarmCtrl,
        nowProvider: () => fakeNow,
      );

      await presetCtrl.updateDailyAlarmSchedule(
        hour: 7,
        minute: 0,
        isEnabled: true,
      );

      expect(bridge.scheduleNativeCalls, 1);
      expect(coordinator.nextScheduledTarget, DateTime(2026, 12, 15, 7, 0));
      expect(coordinator.countdownLabel, 'Armed · Rings in 30s');

      // Advance simulated clock to 07:00:00 and evaluate due check.
      fakeNow = DateTime(2026, 12, 15, 7, 0, 0);
      coordinator.checkAndFireIfDue();
      await Future<void>.delayed(Duration.zero);

      expect(alarmCtrl.isRinging, isTrue);
      expect(alarmCtrl.activeMaxAlertMinutes, 20);
      expect(
        alarmCtrl.activeOutputMode,
        AlarmOutputMode.audibleAndVibration,
      );
      // Next target immediately rolled forward to tomorrow (Dec 16, 07:00).
      expect(coordinator.nextScheduledTarget, DateTime(2026, 12, 16, 7, 0));

      await alarmCtrl.stopAlarm();
      playGate.complete();
      await presetCtrl.updateDailyAlarmSchedule(isEnabled: false);
      expect(bridge.cancelNativeCalls, 1);

      coordinator.dispose();
      alarmCtrl.dispose();
    });

    test('surfaces non-crashing recovery state when OS background notification permission is denied', () async {
      final bridge = FakeVoicePlatformBridge()
        ..simulateSchedulePermissionDenied = true;
      final presetCtrl = PresetMessageController(bridge: bridge);
      await presetCtrl.initialize();

      final ok = await presetCtrl.updateDailyAlarmSchedule(
        hour: 6,
        minute: 30,
        isEnabled: true,
      );

      expect(ok, isTrue);
      expect(presetCtrl.dailySchedule.isEnabled, isTrue);
      expect(presetCtrl.osSchedulePermissionDenied, isTrue);
      expect(presetCtrl.statusIsWarning, isTrue);
      expect(presetCtrl.statusBanner, contains('permission was denied'));
    });
  });

  testWidgets(
    'Feature 5 UI displays Daily Wake-Up Alarm card, arms +1 Min quick test, shows denied-permission warning, and disarms cleanly',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge()
        ..simulateSchedulePermissionDenied = true;
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      await tester.pumpWidget(RousegridApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.text('Daily Wake-Up Alarm'), findsOneWidget);
      expect(find.text('07:00 AM'), findsOneWidget);
      expect(find.textContaining('07:00 ('), findsNothing);

      // Batch 6 Item 10/17: Arm +1 Min (Quick Test) is removed from Daily Wake-Up Alarm.
      expect(find.byKey(const Key('quick_arm_next_minute_button')), findsNothing);
      expect(find.text('Arm +1 Min (Quick Test)'), findsNothing);

      // Arm via Edit Alarm -> Notify with alarm -> Save to trigger denied-permission warning.
      final armEditAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
      await tester.ensureVisible(armEditAlarmBtn);
      expect(tester.getSize(armEditAlarmBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(armEditAlarmBtn);
      await tester.pumpAndSettle();

      final notifyWithAlarm = find.byKey(
        const Key('calendar_event_alert_notify_with_alarm'),
      );
      await tester.ensureVisible(notifyWithAlarm);
      await tester.tap(notifyWithAlarm);
      await tester.pumpAndSettle();

      final armSaveBtn = find.byKey(const Key('calendar_event_save_button'));
      await tester.ensureVisible(armSaveBtn);
      await tester.tap(armSaveBtn);
      await tester.pumpAndSettle();

      expect(controller.dailySchedule.isEnabled, isTrue);
      expect(
        find.byKey(const Key('os_schedule_permission_warning')),
        findsOneWidget,
      );

      // Verify >= 48 dp one-tap Open Alarm Permission Settings deep-link button (`Android 13-17` UX).
      final openPermBtn = find.byKey(
        const Key('open_alarm_permission_settings_button'),
      );
      await tester.ensureVisible(openPermBtn);
      expect(openPermBtn, findsOneWidget);
      expect(tester.getSize(openPermBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(openPermBtn);
      await tester.pump();
      expect(bridge.openPermissionSettingsCalls, 1);

      // Simulate user granting Alarms & Notifications in System Settings and returning (`resumed`).
      bridge.simulateSchedulePermissionDenied = false;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(controller.osSchedulePermissionDenied, isFalse);
      expect(
        find.byKey(const Key('os_schedule_permission_warning')),
        findsNothing,
      );
      expect(openPermBtn, findsNothing);

      // Toggle switch is removed from Daily Wake-Up Alarm; disarm cleanly via Edit Alarm -> No alert -> Save.
      expect(
        find.byKey(const Key('daily_alarm_enable_switch')),
        findsNothing,
      );
      final editAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
      await tester.ensureVisible(editAlarmBtn);
      await tester.tap(editAlarmBtn);
      await tester.pumpAndSettle();

      final noAlertBtn = find.byKey(const Key('calendar_event_alert_no_alert'));
      await tester.ensureVisible(noAlertBtn);
      await tester.tap(noAlertBtn);
      await tester.pumpAndSettle();

      final saveBtn = find.byKey(const Key('calendar_event_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(controller.dailySchedule.isEnabled, isFalse);
      expect(
        find.text('No alert — Open Edit Alarm to arm daily wake-up alarm'),
        findsOneWidget,
      );
    },
  );
}
