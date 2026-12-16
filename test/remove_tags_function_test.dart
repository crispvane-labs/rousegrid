import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/daily_alarm_schedule_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 5 Item 6 of 6 — Delete Tags Function & Associated Button and Codes',
    () {
      test(
        'DailyAlarmSchedule omits tags from JSON while safely upgrading legacy stored JSON containing tags',
        () {
          const schedule = DailyAlarmSchedule(
            hour: 6,
            minute: 30,
            isEnabled: true,
            title: 'Morning Water Reminder',
            startDateIso: '2026-12-18',
          );

          final encoded = schedule.toStorageJson();
          final decoded = jsonDecode(encoded) as Map<String, dynamic>;
          expect(decoded.containsKey('tags'), isFalse);

          // Legacy persisted JSON containing removed tags field upgrades cleanly.
          final legacyJson = jsonEncode(<String, dynamic>{
            'hour': 6,
            'minute': 30,
            'isEnabled': true,
            'title': 'Morning Water Reminder',
            'startDateIso': '2026-12-18',
            'tags': <String>['morning', 'water', 'hydration'],
          });
          final upgraded = DailyAlarmSchedule.fromStorageJson(legacyJson);
          expect(upgraded, schedule);
        },
      );

      testWidgets(
        'Edit Alarm and Homescreen render zero Tags headers, Add tag textfields, Add tag buttons, or tag chip displays',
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

          // Homescreen renders zero scheduled event tags row.
          expect(
            find.byKey(const Key('scheduled_event_tags_text')),
            findsNothing,
          );

          final editBtn = find.byKey(const Key('pick_wake_up_time_button'));
          await tester.ensureVisible(editBtn);
          await tester.pumpAndSettle();
          await tester.tap(editBtn);
          await tester.pumpAndSettle();

          // Edit Alarm renders zero Tags header, textbox, Add button, or tag chips.
          expect(find.text('Tags'), findsNothing);
          expect(find.text('Add tag (e.g. morning, water)'), findsNothing);
          expect(
            find.byKey(const Key('calendar_event_new_tag_textfield')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('calendar_event_add_tag_button')),
            findsNothing,
          );

          // Saving Edit Alarm works cleanly without Tags.
          final saveBtn = find.byKey(const Key('calendar_event_save_button'));
          await tester.ensureVisible(saveBtn);
          await tester.pumpAndSettle();
          await tester.tap(saveBtn);
          await tester.pumpAndSettle();

          expect(find.byType(BottomSheet), findsNothing);
          expect(
            find.byKey(const Key('scheduled_event_tags_text')),
            findsNothing,
          );
          controller.dispose();
        },
      );
    },
  );
}
