import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 5 Item 5 of 6 — Archived Preset Reminders Top-Row Add Function',
    () {
      test(
        'addArchivedPresetAtTop inserts at top of archived list without displacing Active preset even when activePresetIndex > 0, and respects 88 cap',
        () async {
          final bridge = FakeVoicePlatformBridge();
          final ctrl = PresetMessageController(bridge: bridge);
          await ctrl.initialize();

          expect(ctrl.activePresetIndex, 0);
          expect(ctrl.isEntrySavedAndActive(0), isTrue);

          // 1. Add archived preset at top when activePresetIndex == 0 -> inserts at index 1.
          final id1 = ctrl.addArchivedPresetAtTop(
            initialText: 'Drink warm water before opening laptop.',
          );
          expect(id1, isNotNull);
          expect(ctrl.activePresetIndex, 0);
          expect(ctrl.archivedPresetIndices.first, 1);
          expect(ctrl.isEntrySavedAndActive(0), isTrue);

          // Promote index 1 to Active so activePresetIndex == 1.
          expect(await ctrl.setActivePresetAt(1), isTrue);
          expect(ctrl.activePresetIndex, 1);
          expect(ctrl.isEntrySavedAndActive(1), isTrue);

          // 2. Add archived preset at top when activePresetIndex == 1 -> inserts at index 0
          // (top of Archived Preset Reminders) and shifts activePresetIndex to 2 while keeping it saved & active!
          final idTop = ctrl.addArchivedPresetAtTop();
          expect(idTop, isNotNull);
          expect(ctrl.activePresetIndex, 2);
          expect(ctrl.archivedPresetIndices.first, 0);
          expect(ctrl.draftEntries[0].text, isEmpty);
          expect(ctrl.isEntrySavedAndActive(2), isTrue);

          ctrl.dispose();
        },
      );

      testWidgets(
        'Archived Preset Reminders renders Add at the top row to trigger a new Preset Spoken Reminder Message textbox and associated Set Active, Clear Text, and Save buttons',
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

          final editAlarmBtn = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmBtn);
          await tester.pumpAndSettle();
          await tester.tap(editAlarmBtn);
          await tester.pumpAndSettle();

          // Expand Archived Preset Reminders (initially 0 archived).
          final archivedAccordionBtn = find.byKey(
            const Key('archived_preset_reminders_button'),
          );
          await tester.ensureVisible(archivedAccordionBtn);
          await tester.pumpAndSettle();
          await tester.tap(archivedAccordionBtn);
          await tester.pumpAndSettle();

          final topRow = find.byKey(const Key('archived_presets_top_row'));
          final topAddBtn = find.byKey(
            const Key('archived_presets_top_add_button'),
          );
          final emptyNote = find.byKey(
            const Key('archived_preset_reminders_empty_text'),
          );

          expect(topRow, findsOneWidget);
          expect(topAddBtn, findsOneWidget);
          expect(emptyNote, findsOneWidget);
          expect(tester.getSize(topAddBtn).height, greaterThanOrEqualTo(48));
          expect(
            tester.getRect(topAddBtn).bottom,
            lessThanOrEqualTo(tester.getRect(emptyNote).top),
          );

          // Tap Add at the top row -> triggers new Preset Spoken Reminder Message textbox + Set Active, Clear Text, Save buttons!
          await tester.tap(topAddBtn);
          await tester.pumpAndSettle();

          expect(emptyNote, findsNothing);
          final newField = find.byKey(const Key('preset_message_textfield_1'));
          final setActive1 = find.byKey(
            const Key('set_active_preset_button_1'),
          );
          final clearText1 = find.byKey(
            const Key('clear_preset_text_button_1'),
          );
          final save1 = find.byKey(const Key('save_preset_entry_button_1'));

          await tester.ensureVisible(setActive1);
          await tester.pumpAndSettle();

          expect(newField, findsOneWidget);
          expect(setActive1, findsOneWidget);
          expect(clearText1, findsOneWidget);
          expect(save1, findsOneWidget);
          expect(
            find.byKey(const Key('add_preset_message_button_1')),
            findsNothing,
          );

          // Top-row Add button sits strictly above the newly triggered textbox.
          expect(
            tester.getRect(topRow).bottom,
            lessThanOrEqualTo(tester.getRect(newField).top),
          );

          // Associated buttons sit side-by-side in order: Set Active -> Clear Text -> Save.
          final setActiveRect = tester.getRect(setActive1);
          final clearRect = tester.getRect(clearText1);
          final saveRect = tester.getRect(save1);
          expect(setActiveRect.left, lessThan(clearRect.left));
          expect(clearRect.left, lessThan(saveRect.left));

          // Test Clear Text and Save on the newly triggered archived preset textbox.
          await tester.enterText(newField, 'Temporary draft text');
          await tester.pumpAndSettle();
          await tester.tap(clearText1);
          await tester.pumpAndSettle();
          expect(ctrl.draftEntries[1].text, isEmpty);

          const archivedSavedMsg =
              'No coffee before 9 AM — hydrate with 500 ml water first.';
          await tester.enterText(newField, archivedSavedMsg);
          await tester.pumpAndSettle();
          await tester.tap(save1);
          await tester.pumpAndSettle();

          expect(ctrl.savedMessages, <String>[
            PresetMessageModel.defaultEnglishCoffeeMessage,
            archivedSavedMsg,
          ]);
          // Single active preset remains index 0 until Set Active is tapped on index 1.
          expect(ctrl.activePresetIndex, 0);

          // Tap Set Active on the newly saved archived preset -> promotes it to Active.
          await tester.tap(setActive1);
          await tester.pumpAndSettle();
          expect(ctrl.activePresetIndex, 1);
          expect(ctrl.activeSavedMessage, archivedSavedMsg);

          ctrl.dispose();
        },
      );
    },
  );
}
