import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 8 of 14 — Boolean & Operator Search Above Preset Spoken Reminder Messages', () {
    test(
      'filters multi-entry preset messages via Boolean AND/OR/NOT, phrases, wildcards, AROUND(N), #tags, and lang:/index: operators',
      () async {
        final bridge = FakeVoicePlatformBridge();
        final ctrl = PresetMessageController(bridge: bridge);
        await ctrl.initialize();

        // Entry 0: default English coffee message
        // Entry 1: Mandarin coffee message
        // Entry 2: tagged hydration & thyroid reminder
        ctrl.addPresetMessageAfter(
          0,
          initialText: PresetMessageModel.defaultMandarinCoffeeMessage,
        );
        ctrl.addPresetMessageAfter(
          1,
          initialText:
              'Take morning thyroid tablet with pure water first #health #routine',
        );
        await ctrl.savePresetMessage();

        // 1. Empty query shows all 3 entries.
        expect(ctrl.filteredDraftEntryIndices, [0, 1, 2]);

        // 2. Core Boolean + parentheses + NOT / -exclude
        ctrl.setPresetSearchQuery('(coffee OR 咖啡) AND NOT mandarin_absent');
        expect(ctrl.filteredDraftEntryIndices, [0, 1]);

        ctrl.setPresetSearchQuery('(water OR 温水) -coffee -咖啡');
        expect(ctrl.filteredDraftEntryIndices, [2]);

        // 3. Exact phrase & prefix wildcard
        ctrl.setPresetSearchQuery('"glass of water"');
        expect(ctrl.filteredDraftEntryIndices, [0]);

        ctrl.setPresetSearchQuery('thyr*');
        expect(ctrl.filteredDraftEntryIndices, [2]);

        // 4. Proximity operator AROUND(N)
        ctrl.setPresetSearchQuery('thyroid AROUND(4) water');
        expect(ctrl.filteredDraftEntryIndices, [2]);
        ctrl.setPresetSearchQuery('Good AROUND(1) water');
        expect(ctrl.filteredDraftEntryIndices, isEmpty);

        // 5. Hashtags, has:tag, is:untagged, lang:, and index:
        ctrl.setPresetSearchQuery('#health');
        expect(ctrl.filteredDraftEntryIndices, [2]);

        ctrl.setPresetSearchQuery('has:tag');
        expect(ctrl.filteredDraftEntryIndices, [2]);

        ctrl.setPresetSearchQuery('is:untagged');
        expect(ctrl.filteredDraftEntryIndices, [0, 1]);

        ctrl.setPresetSearchQuery('lang:zh');
        expect(ctrl.filteredDraftEntryIndices, [1]);

        ctrl.setPresetSearchQuery('index:2');
        expect(ctrl.filteredDraftEntryIndices, [1]);

        // Underlying draftEntries remain 100% intact across all filter queries.
        expect(ctrl.draftEntries.length, 3);
        ctrl.dispose();
      },
    );

    testWidgets(
      'Search box renders above 1st Preset Spoken Reminder Message textbox, filters live, and clears cleanly',
      (tester) async {
        final bridge = FakeVoicePlatformBridge();
        final ctrl = PresetMessageController(bridge: bridge);
        await ctrl.initialize();
        ctrl.addPresetMessageAfter(
          0,
          initialText: PresetMessageModel.defaultMandarinCoffeeMessage,
        );
        await ctrl.savePresetMessage();

        await tester.pumpWidget(RousegridApp(controller: ctrl));
        await tester.pumpAndSettle();

        final searchBox = find.byKey(
          const Key('preset_messages_search_textfield'),
        );
        final firstField = find.byKey(const Key('preset_message_textfield'));
        final secondField = find.byKey(const Key('preset_message_textfield_1'));

        // Search Preset Messages and Preset Spoken Reminder Message are integrated inside Edit Alarm.
        expect(searchBox, findsNothing);
        expect(firstField, findsNothing);

        final editAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
        await tester.ensureVisible(editAlarmBtn);
        await tester.tap(editAlarmBtn);
        await tester.pumpAndSettle();

        await tester.ensureVisible(searchBox);
        await tester.pumpAndSettle();
        expect(searchBox, findsOneWidget);
        await tester.ensureVisible(firstField);
        await tester.pumpAndSettle();
        expect(firstField, findsOneWidget);
        // Homescreen hides non-active saved textboxes under 'Archived Preset Reminders' by default.
        expect(secondField, findsNothing);

        // Search textbox is positioned strictly above the active preset message textbox.
        expect(
          tester.getTopLeft(searchBox).dy,
          lessThan(tester.getTopLeft(firstField).dy),
        );

        // Filter to archived Mandarin entry using lang:zh AND 温水 -> auto-reveals matching archived entry!
        await tester.enterText(searchBox, 'lang:zh AND 温水');
        await tester.pumpAndSettle();

        expect(
          find.text('Showing 1 of 2 preset messages'),
          findsOneWidget,
        );
        expect(firstField, findsNothing);
        expect(secondField, findsOneWidget);

        // Enter non-matching query -> shows empty-filter card + Clear Search Filter button.
        await tester.enterText(searchBox, 'nonexistent_keyword_xyz');
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('preset_search_empty_state_card')),
          findsOneWidget,
        );
        final clearEmptyBtn = find.byKey(
          const Key('clear_preset_search_empty_button'),
        );
        await tester.ensureVisible(clearEmptyBtn);
        await tester.tap(clearEmptyBtn);
        await tester.pumpAndSettle();

        // Clearing search restores homescreen to single active textbox + nested Archived Preset Reminders!
        expect(firstField, findsOneWidget);
        expect(secondField, findsNothing);
        ctrl.dispose();
      },
    );
  });
}
