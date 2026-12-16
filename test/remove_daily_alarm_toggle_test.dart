import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Item 8 of 10 — Remove Toggle Button of Daily Wake-Up Alarm & Associated Functions',
    () {
      testWidgets(
        'renders zero Switch toggle buttons inside Daily Wake-Up Alarm card and arms/disarms exclusively through Edit Alarm Alerts',
        (WidgetTester tester) async {
          tester.view.physicalSize = const Size(1344, 2992);
          tester.view.devicePixelRatio = 2.625;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final bridge = FakeVoicePlatformBridge();
          final ctrl = PresetMessageController(bridge: bridge);
          await ctrl.initialize();

          await tester.pumpWidget(RousegridApp(controller: ctrl));
          await tester.pumpAndSettle();

          final scheduleCard = find.byKey(
            const Key('daily_alarm_schedule_card'),
          );
          expect(scheduleCard, findsOneWidget);

          // 1. Toggle switch and legacy toggle copy are completely removed from Daily Wake-Up Alarm.
          expect(
            find.byKey(const Key('daily_alarm_enable_switch')),
            findsNothing,
          );
          expect(
            find.descendant(of: scheduleCard, matching: find.byType(Switch)),
            findsNothing,
          );
          expect(find.textContaining('Toggle switch'), findsNothing);
          expect(
            find.text('No alert — Open Edit Alarm to arm daily wake-up alarm'),
            findsOneWidget,
          );

          // 2. Open Edit Alarm -> choose 'Notify with alarm' -> Save -> arms Daily Wake-Up Alarm cleanly.
          final editAlarmBtn = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmBtn);
          await tester.tap(editAlarmBtn);
          await tester.pumpAndSettle();

          final notifyAlarmBtn = find.byKey(
            const Key('calendar_event_alert_notify_with_alarm'),
          );
          await tester.ensureVisible(notifyAlarmBtn);
          await tester.tap(notifyAlarmBtn);
          await tester.pumpAndSettle();

          final saveBtn = find.byKey(const Key('calendar_event_save_button'));
          await tester.ensureVisible(saveBtn);
          await tester.tap(saveBtn);
          await tester.pumpAndSettle();

          expect(ctrl.dailySchedule.isEnabled, isTrue);
          expect(find.textContaining('Armed · Rings in'), findsOneWidget);

          // 3. Re-open Edit Alarm -> choose 'No alert' -> Save -> disarms cleanly with zero timers left open.
          await tester.ensureVisible(editAlarmBtn);
          await tester.tap(editAlarmBtn);
          await tester.pumpAndSettle();

          final noAlertBtn = find.byKey(
            const Key('calendar_event_alert_no_alert'),
          );
          await tester.ensureVisible(noAlertBtn);
          await tester.tap(noAlertBtn);
          await tester.pumpAndSettle();

          await tester.ensureVisible(saveBtn);
          await tester.tap(saveBtn);
          await tester.pumpAndSettle();

          expect(ctrl.dailySchedule.isEnabled, isFalse);
          expect(
            find.text('No alert — Open Edit Alarm to arm daily wake-up alarm'),
            findsOneWidget,
          );

          ctrl.dispose();
        },
      );
    },
  );
}
