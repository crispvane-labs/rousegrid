import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/daily_alarm_schedule_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 5 Item 3 of 6 — Delete Repeat Function & Associated Codes/Functions',
    () {
      test(
        'DailyAlarmSchedule omits all Repeat and recurrence fields from JSON while safely upgrading legacy stored JSON',
        () {
          const schedule = DailyAlarmSchedule(
            hour: 6,
            minute: 45,
            isEnabled: true,
            title: 'No Coffee Morning Alarm',
            startDateIso: '2026-12-18',
          );

          final encoded = schedule.toStorageJson();
          final decoded = jsonDecode(encoded) as Map<String, dynamic>;
          for (final removedKey in <String>[
            'repeatPreset',
            'customInterval',
            'customUnit',
            'customWeekDays',
            'monthlySubMode',
            'customMonthDays',
            'customYearMonths',
            'yearlyUseOrdinal',
            'ordinalPosition',
            'relativeDayUnit',
            'endMode',
            'endUntilDateIso',
            'endOccurrences',
          ]) {
            expect(
              decoded.containsKey(removedKey),
              isFalse,
              reason: 'Expected $removedKey to be removed from JSON output',
            );
          }

          // Legacy persisted JSON containing all legacy recurrence fields upgrades cleanly.
          final legacyJson = jsonEncode(<String, dynamic>{
            'hour': 6,
            'minute': 45,
            'isEnabled': true,
            'title': 'No Coffee Morning Alarm',
            'startDateIso': '2026-12-18',
            'repeatPreset': 'CUSTOM',
            'customInterval': 2,
            'customUnit': 'WEEK',
            'customWeekDays': <int>[1, 3, 5],
            'monthlySubMode': 'ON_THE_ORDINAL',
            'customMonthDays': <int>[1, 15],
            'customYearMonths': <int>[1, 6, 12],
            'yearlyUseOrdinal': true,
            'ordinalPosition': 'SECOND',
            'relativeDayUnit': 'MONDAY',
            'endMode': 'AFTER_OCCURRENCES',
            'endUntilDateIso': '2027-06-01',
            'endOccurrences': 10,
          });
          final upgraded = DailyAlarmSchedule.fromStorageJson(legacyJson);
          expect(upgraded.hour, 6);
          expect(upgraded.minute, 45);
          expect(upgraded.isEnabled, isTrue);
          expect(upgraded.effectiveTitle, 'No Coffee Morning Alarm');
          expect(upgraded.startDateIso, '2026-12-18');
        },
      );

      testWidgets(
        'Homescreen, Edit Alarm, and Settings display zero Repeat dropdowns, recurrence cards, or Schedule repeat summaries',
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

          // Homescreen has zero Schedule repeat summary row.
          expect(
            find.byKey(const Key('scheduled_repeat_summary_text')),
            findsNothing,
          );
          expect(find.textContaining('Repeat everyday'), findsNothing);
          expect(find.textContaining('Does not repeat'), findsNothing);

          // Open Edit Alarm and verify Repeat section is completely deleted.
          final editBtn = find.byKey(const Key('pick_wake_up_time_button'));
          await tester.ensureVisible(editBtn);
          await tester.pumpAndSettle();
          await tester.tap(editBtn);
          await tester.pumpAndSettle();

          expect(find.text('Repeat'), findsNothing);
          expect(
            find.byKey(const Key('calendar_event_repeat_dropdown')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('calendar_event_repeat_config_card')),
            findsNothing,
          );
          expect(find.text('Repeats every'), findsNothing);
          expect(find.text('Ends'), findsNothing);
          expect(
            find.byKey(const Key('calendar_event_ends_never_row')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('calendar_event_ends_on_date_button')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('calendar_event_occurrences_textfield')),
            findsNothing,
          );

          // Region / Time Zone is followed directly by Alerts.
          final tzBtn = find.byKey(const Key('calendar_event_timezone_button'));
          final alertsHeader = find.text('Alerts');
          expect(tzBtn, findsOneWidget);
          expect(alertsHeader, findsOneWidget);
          expect(
            tester.getRect(tzBtn).bottom,
            lessThanOrEqualTo(tester.getRect(alertsHeader).top),
          );

          // Select Notify with alarm & vibration and Save -> arms cleanly without Repeat banner suffix.
          final alertBtn = find.byKey(
            const Key('calendar_event_alert_notify_with_alarm_and_vibration'),
          );
          await tester.ensureVisible(alertBtn);
          await tester.pumpAndSettle();
          await tester.tap(alertBtn);
          await tester.pumpAndSettle();

          final saveBtn = find.byKey(const Key('calendar_event_save_button'));
          await tester.ensureVisible(saveBtn);
          await tester.pumpAndSettle();
          await tester.tap(saveBtn);
          await tester.pumpAndSettle();

          expect(controller.dailySchedule.isEnabled, isTrue);
          expect(
            controller.statusBanner?.contains('Repeat everyday') ?? false,
            isFalse,
          );
          controller.dispose();
        },
      );
    },
  );
}
