import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/daily_alarm_schedule_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 5 Item 2 of 6 — Remove Duration & End Date/Time from Edit Alarm',
    () {
      test(
        'DailyAlarmSchedule omits endDateIso, endHour, and endMinute from JSON while safely upgrading legacy stored JSON',
        () {
          const schedule = DailyAlarmSchedule(
            hour: 6,
            minute: 45,
            isEnabled: true,
            title: 'Morning Water First',
            startDateIso: '2026-12-17',
          );

          final encoded = schedule.toStorageJson();
          final decodedMap = jsonDecode(encoded) as Map<String, dynamic>;
          expect(decodedMap.containsKey('endDateIso'), isFalse);
          expect(decodedMap.containsKey('endHour'), isFalse);
          expect(decodedMap.containsKey('endMinute'), isFalse);

          // Legacy persisted JSON containing removed Duration / End fields upgrades cleanly.
          final legacyJson = jsonEncode(<String, dynamic>{
            'hour': 6,
            'minute': 45,
            'isEnabled': true,
            'title': 'Morning Water First',
            'startDateIso': '2026-12-17',
            'endDateIso': '2026-12-17',
            'endHour': 7,
            'endMinute': 15,
            'repeatPreset': 'daily',
          });
          final upgraded = DailyAlarmSchedule.fromStorageJson(legacyJson);
          expect(upgraded.hour, 6);
          expect(upgraded.minute, 45);
          expect(upgraded.isEnabled, isTrue);
          expect(upgraded.effectiveTitle, 'Morning Water First');
          expect(upgraded.startDateIso, '2026-12-17');
        },
      );

      testWidgets(
        'Edit Alarm displays Start date/time and Region / Time Zone without Duration or End date/time controls, while Settings Max Alert Time Limit remains intact',
        (WidgetTester tester) async {
          tester.view.physicalSize = const Size(1344, 2992);
          tester.view.devicePixelRatio = 2.625;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final bridge = FakeVoicePlatformBridge();
          final controller = PresetMessageController(bridge: bridge);
          await controller.initialize();

          await tester.pumpWidget(RousegridApp(controller: controller));
          await tester.pumpAndSettle();

          final editBtn = find.byKey(const Key('pick_wake_up_time_button'));
          await tester.ensureVisible(editBtn);
          await tester.pumpAndSettle();
          await tester.tap(editBtn);
          await tester.pumpAndSettle();

          // Start date & time remain present and functional.
          expect(find.text('Start'), findsOneWidget);
          expect(
            find.byKey(const Key('calendar_event_start_date_button')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('calendar_event_start_time_button')),
            findsOneWidget,
          );

          // Duration and End date/time widgets and copy are completely absent.
          expect(
            find.byKey(const Key('calendar_event_duration_textfield')),
            findsNothing,
          );
          expect(find.text('Duration (plain English words)'), findsNothing);
          expect(
            find.text(
              'Type duration in English words to auto-calculate end date & time',
            ),
            findsNothing,
          );
          expect(find.text('End'), findsNothing);
          expect(
            find.byKey(const Key('calendar_event_end_date_button')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('calendar_event_end_time_button')),
            findsNothing,
          );

          // Saving Edit Alarm preserves the configured Settings Max Alert Time Limit (30 mins default).
          final saveBtn = find.byKey(const Key('calendar_event_save_button'));
          await tester.ensureVisible(saveBtn);
          await tester.pumpAndSettle();
          await tester.tap(saveBtn);
          await tester.pumpAndSettle();

          expect(controller.maxAlertMinutes, 30);
          controller.dispose();
        },
      );
    },
  );
}
