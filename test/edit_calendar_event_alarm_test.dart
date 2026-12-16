import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/alarm/daily_alarm_schedule_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/nlp/diemleaf_time_nlp.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 11 of 14 — Diemleaf Edit Calendar Event Alarm Scheduler', () {
    test('parses Diemleaf plain-English durations, number words, and Time Travel month/year jumps', () {
      expect(
        PlainEnglishDurationParser.filterPlainEnglishInput(
          'forty 45 five minutes!',
        ),
        'forty  five minutes',
      );
      expect(
        PlainEnglishDurationParser.parseMinutes('forty five minutes'),
        45,
      );
      expect(
        PlainEnglishDurationParser.parseMinutes('fourty five minutes'),
        45,
      );
      expect(
        PlainEnglishDurationParser.parseMinutes('one and a half hours'),
        90,
      );
      expect(PlainEnglishDurationParser.parseMinutes('half an hour'), 30);
      expect(PlainEnglishDurationParser.parseMinutes('45 minutes'), isNull);

      expect(EnglishNumberWordNormalizer.parseNumberOrWords('five'), 5);
      expect(
        EnglishNumberWordNormalizer.parseNumberOrWords('twenty twenty seven'),
        2027,
      );

      const dec2026 = YearMonthValue(2026, 12);
      expect(
        MonthYearJumpParser.parseMonthJump(
          rawInput: 'March',
          currentDisplayed: dec2026,
        ),
        const YearMonthValue(2026, 3),
      );
      expect(
        MonthYearJumpParser.parseMonthJump(
          rawInput: 'next month',
          currentDisplayed: dec2026,
        ),
        const YearMonthValue(2027, 1),
      );
      expect(
        MonthYearJumpParser.parseYearJump(
          rawInput: 'twenty twenty eight',
          currentDisplayedYear: 2026,
        ),
        2028,
      );
    });

    test('evaluates custom weekly weekday cubes, bounded occurrence limits, and JSON persistence', () {
      final monWedFri = DailyAlarmSchedule(
        hour: 6,
        minute: 30,
        isEnabled: true,
        title: 'Hydrate Before Coffee',
        isPinned: true,
        startDateIso: '2026-12-14', // Monday
        repeatPreset: AlarmRepeatPreset.custom,
        customInterval: 1,
        customUnit: AlarmCustomUnit.week,
        customWeekDays: const <int>[
          DateTime.monday,
          DateTime.wednesday,
          DateTime.friday,
        ],
        endMode: AlarmRepeatEndMode.afterOccurrences,
        endOccurrences: 2,
        tags: const <String>['morning', 'water'],
      );

      // Monday 07:00 is after 1st occurrence (Mon Dec 14 06:30); 2nd occurrence is Wed Dec 16 06:30.
      expect(
        monWedFri.nextOccurrenceOrNullAfter(DateTime(2026, 12, 14, 7, 0)),
        DateTime(2026, 12, 16, 6, 30),
      );
      // After Wed Dec 16 06:31, all 2 occurrences have elapsed -> returns null.
      expect(
        monWedFri.nextOccurrenceOrNullAfter(DateTime(2026, 12, 16, 6, 31)),
        isNull,
      );

      final roundTripped = DailyAlarmSchedule.fromStorageJson(
        monWedFri.toStorageJson(),
      );
      expect(roundTripped, monWedFri);
      expect(roundTripped.isPinned, isTrue);
      expect(roundTripped.effectiveTitle, 'Hydrate Before Coffee');
    });

    testWidgets(
      'opens Diemleaf Edit Alarm sheet, toggles Not Pinned / Pinned monochrome button, auto-highlights Set Time number pad, updates duration, saves alert & tags, and supports two-step Confirm Deletion',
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
        expect(find.text('Edit Alarm'), findsOneWidget);
        expect(find.text('Edit Calendar Event'), findsNothing);
        await tester.tap(editBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('edit_calendar_event_header_text')),
          findsOneWidget,
        );
        expect(find.text('Edit Alarm'), findsWidgets);

        // 1. Verify initial 'Not Pinned' button -> tap -> changes to 'Pinned' (no star icon).
        final pinBtn = find.byKey(const Key('calendar_event_pinned_button'));
        expect(find.text('Not Pinned'), findsOneWidget);
        expect(find.byIcon(Icons.star), findsNothing);
        await tester.tap(pinBtn);
        await tester.pumpAndSettle();
        expect(find.text('Pinned'), findsOneWidget);
        expect(find.text('Not Pinned'), findsNothing);
        expect(find.byIcon(Icons.star), findsNothing);

        // 2. Edit event title.
        await tester.enterText(
          find.byKey(const Key('calendar_event_title_textfield')),
          'Drink Water First Alarm',
        );
        await tester.pump();

        // 3. Open Start Time -> DiemleafSetTimeDialog opens directly in Number Pad mode -> verify ONLY Hour is highlighted (Select-All) & type via number pad.
        await tester.tap(
          find.byKey(const Key('calendar_event_start_time_button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('diemleaf_set_time_dialog')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('diemleaf_set_time_toggle_mode_button')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('diemleaf_clock_hour_option_12')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('diemleaf_clock_min_option_0')),
          findsNothing,
        );

        final hourField = tester.widget<TextField>(
          find.byKey(const Key('diemleaf_set_time_hour_textfield')),
        );
        expect(hourField.controller!.selection.baseOffset, 0);
        expect(
          hourField.controller!.selection.extentOffset,
          hourField.controller!.text.length,
        );

        final initialMinField = tester.widget<TextField>(
          find.byKey(const Key('diemleaf_set_time_minute_textfield')),
        );
        expect(initialMinField.controller!.selection.isCollapsed, isTrue);

        await tester.tap(find.byKey(const Key('set_time_numpad_key_6')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('diemleaf_set_time_minute_textfield')),
        );
        await tester.pumpAndSettle();
        final minField = tester.widget<TextField>(
          find.byKey(const Key('diemleaf_set_time_minute_textfield')),
        );
        expect(minField.controller!.selection.baseOffset, 0);
        expect(
          minField.controller!.selection.extentOffset,
          minField.controller!.text.length,
        );
        await tester.tap(find.byKey(const Key('set_time_numpad_key_1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('set_time_numpad_key_5')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('diemleaf_set_time_ok_button')));
        await tester.pumpAndSettle();

        // 4. Enter plain-English duration ("twenty five minutes") -> auto-updates End Time & maxAlertMinutes.
        await tester.enterText(
          find.byKey(const Key('calendar_event_duration_textfield')),
          'twenty five minutes',
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Auto-updated end date/time (+25 minutes)'),
          findsOneWidget,
        );

        // 5. Select "Notify with alarm & vibration" in Diemleaf 4-button Alerts selector.
        final vibrateAlertBtn = find.byKey(
          const Key('calendar_event_alert_notify_with_alarm_and_vibration'),
        );
        await tester.ensureVisible(vibrateAlertBtn);
        await tester.tap(vibrateAlertBtn);
        await tester.pumpAndSettle();

        // 6. Add tag "#hydration" and Save.
        final tagInput = find.byKey(
          const Key('calendar_event_new_tag_textfield'),
        );
        await tester.ensureVisible(tagInput);
        await tester.enterText(tagInput, 'hydration');
        await tester.tap(
          find.byKey(const Key('calendar_event_add_tag_button')),
        );
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const Key('calendar_event_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(controller.dailySchedule.isEnabled, isTrue);
        expect(controller.dailySchedule.hour, 6);
        expect(controller.dailySchedule.minute, 15);
        expect(controller.dailySchedule.isPinned, isTrue);
        expect(controller.dailySchedule.effectiveTitle, 'Drink Water First Alarm');
        expect(controller.maxAlertMinutes, 25);
        expect(
          controller.alarmOutputMode,
          AlarmOutputMode.audibleAndVibration,
        );
        expect(
          find.byKey(const Key('scheduled_event_pinned_badge')),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.star), findsNothing);
        expect(find.text('Drink Water First Alarm'), findsOneWidget);
        expect(find.text('#hydration'), findsOneWidget);

        // 7. Re-open Edit Calendar Event and verify two-step Delete -> Confirm Deletion resets cleanly.
        await tester.ensureVisible(editBtn);
        await tester.tap(editBtn);
        await tester.pumpAndSettle();

        final deleteBtn = find.byKey(const Key('calendar_event_delete_button'));
        await tester.ensureVisible(deleteBtn);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();

        final confirmDelete = find.byKey(
          const Key('calendar_event_confirm_delete_item'),
        );
        expect(confirmDelete, findsOneWidget);
        await tester.tap(confirmDelete);
        await tester.pumpAndSettle();

        expect(controller.dailySchedule.isEnabled, isFalse);
        expect(controller.dailySchedule.hour, 7);
        expect(controller.dailySchedule.minute, 0);
        expect(controller.dailySchedule.isPinned, isFalse);
      },
    );
  });
}
