import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Item 7 of 10 — Move & Integrate Search Preset Messages + Preset Spoken Reminder Message Controls into Edit Alarm',
    () {
      testWidgets(
        'rephrases Edit Calendar Event to Edit Alarm, removes preset editor controls from homescreen, integrates Search/Textbox/Set Active/Add/Delete/Save inside Edit Alarm, and atomically saves preset edits on sheet Save',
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

          // 1. Button is rephrased from 'Edit Calendar Event' to 'Edit Alarm'.
          expect(find.text('Edit Calendar Event'), findsNothing);
          final editAlarmBtn = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmBtn);
          expect(editAlarmBtn, findsOneWidget);
          expect(find.text('Edit Alarm'), findsOneWidget);

          // 2. Search Preset Messages, Preset Spoken Reminder Message textbox, and associated
          // preset buttons are NOT displayed on the homescreen.
          expect(
            find.byKey(const Key('preset_messages_search_textfield')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('preset_message_textfield')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('set_active_preset_button_0')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('add_preset_message_button_0')),
            findsNothing,
          );
          expect(find.byKey(const Key('save_preset_button')), findsNothing);

          // 3. Open 'Edit Alarm' -> sheet header reads 'Edit Alarm' and integrates all preset controls.
          await tester.tap(editAlarmBtn);
          await tester.pumpAndSettle();

          final headerText = tester.widget<Text>(
            find.byKey(const Key('edit_calendar_event_header_text')),
          );
          expect(headerText.data, 'Edit Alarm');

          final searchBox = find.byKey(
            const Key('preset_messages_search_textfield'),
          );
          final presetTextbox = find.byKey(
            const Key('preset_message_textfield'),
          );
          final setActiveBtn = find.byKey(
            const Key('set_active_preset_button_0'),
          );
          final addBtn = find.byKey(const Key('add_preset_message_button_0'));
          final archivedBtn = find.byKey(
            const Key('archived_preset_reminders_button'),
          );
          final sheetSaveBtn = find.byKey(
            const Key('calendar_event_save_button'),
          );

          await tester.ensureVisible(searchBox);
          await tester.pumpAndSettle();
          expect(searchBox, findsOneWidget);
          expect(presetTextbox, findsOneWidget);
          expect(setActiveBtn, findsOneWidget);
          expect(addBtn, findsOneWidget);
          expect(archivedBtn, findsOneWidget);
          // Batch 6 Item 13/17: Save Preset Message & Preview Voice below Archived Preset Reminders are removed.
          expect(find.byKey(const Key('save_preset_button')), findsNothing);
          expect(find.byKey(const Key('preview_voice_button')), findsNothing);

          // Search box sits strictly above Preset Spoken Reminder Message textbox inside Edit Alarm.
          expect(
            tester.getTopLeft(searchBox).dy,
            lessThan(tester.getTopLeft(presetTextbox).dy),
          );

          // 4. Test invalid empty preset draft blocks bottom 'Save' cleanly without losing state.
          await tester.enterText(presetTextbox, '');
          await tester.pumpAndSettle();

          await tester.ensureVisible(sheetSaveBtn);
          await tester.tap(sheetSaveBtn);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('calendar_event_error_text')),
            findsOneWidget,
          );
          expect(find.byType(BottomSheet), findsOneWidget);

          // 5. Enter a new custom reminder message + tap bottom 'Save' -> saves preset & schedule atomically!
          await tester.ensureVisible(presetTextbox);
          await tester.enterText(
            presetTextbox,
            'Stop! Drink 500 ml of pure water before touching the coffee machine. #hydration',
          );
          await tester.pumpAndSettle();

          await tester.ensureVisible(sheetSaveBtn);
          await tester.tap(sheetSaveBtn);
          await tester.pumpAndSettle();

          expect(find.byType(BottomSheet), findsNothing);
          expect(
            ctrl.activeSavedMessage,
            'Stop! Drink 500 ml of pure water before touching the coffee machine. #hydration',
          );
          expect(
            find.byKey(const Key('saved_message_summary_text')),
            findsNothing,
          );
          expect(
            find.textContaining('Currently Active Alarm Message'),
            findsNothing,
          );

          ctrl.dispose();
        },
      );
    },
  );
}
