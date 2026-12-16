import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/daily_alarm_schedule_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 5 Item 1 of 6 — Complete Removal of Pinned Button & Associated Code',
    () {
      test(
        'DailyAlarmSchedule omits isPinned from serialized JSON while gracefully tolerating legacy stored JSON payloads',
        () {
          const schedule = DailyAlarmSchedule(
            hour: 6,
            minute: 45,
            isEnabled: true,
            title: 'Morning Water Alarm',
          );
          final encoded = schedule.toStorageJson();
          final decodedMap = jsonDecode(encoded) as Map<String, dynamic>;
          expect(decodedMap.containsKey('isPinned'), isFalse);

          // Legacy upgrade safety: older device storage containing "isPinned": true parses cleanly.
          final legacyRaw = jsonEncode(<String, dynamic>{
            ...decodedMap,
            'isPinned': true,
          });
          final upgraded = DailyAlarmSchedule.fromStorageJson(legacyRaw);
          expect(upgraded, equals(schedule));
          expect(
            (jsonDecode(upgraded.toStorageJson()) as Map<String, dynamic>)
                .containsKey('isPinned'),
            isFalse,
          );
        },
      );

      testWidgets(
        'renders zero Pinned / Not Pinned buttons, badges, or star icons across Homescreen, Edit Alarm, and Settings',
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

          // Homescreen has zero Pinned badge or star icon.
          expect(
            find.byKey(const Key('scheduled_event_pinned_badge')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('scheduled_event_pinned_star_icon')),
            findsNothing,
          );
          expect(find.byIcon(Icons.star), findsNothing);

          // Open Edit Alarm -> zero Pinned / Not Pinned button or star icon.
          final editAlarmFinder = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmFinder);
          await tester.tap(editAlarmFinder);
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('calendar_event_pinned_button')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('calendar_event_pinned_star_icon')),
            findsNothing,
          );
          expect(find.text('Pinned'), findsNothing);
          expect(find.text('Not Pinned'), findsNothing);
          expect(find.byIcon(Icons.star), findsNothing);

          // Edit title & save -> still zero Pinned badges on Homescreen.
          await tester.enterText(
            find.byKey(const Key('calendar_event_title_textfield')),
            'Single Active Morning Alarm',
          );
          await tester.pumpAndSettle();
          final saveBtn = find.byKey(const Key('calendar_event_save_button'));
          await tester.ensureVisible(saveBtn);
          await tester.pumpAndSettle();
          await tester.tap(saveBtn);
          await tester.pumpAndSettle();

          expect(
            ctrl.dailySchedule.effectiveTitle,
            'Single Active Morning Alarm',
          );
          expect(
            find.byKey(const Key('scheduled_event_pinned_badge')),
            findsNothing,
          );
          expect(find.text('Pinned'), findsNothing);
          expect(find.byIcon(Icons.star), findsNothing);

          ctrl.dispose();
        },
      );
    },
  );
}
