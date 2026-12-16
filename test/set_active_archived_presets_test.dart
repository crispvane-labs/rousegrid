import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/interop/preset_markdown_codec.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Item 2 of 10 — Set Active Button, Single Active Preset & Archived Preset Reminders',
    () {
      test(
        'enforces a single active preset at any one time across storage, Markdown sync, portability, and alarm playback',
        () async {
          final bridge = FakeVoicePlatformBridge();
          final ctrl = PresetMessageController(bridge: bridge);
          await ctrl.initialize();

          ctrl.addPresetMessageAfter(
            0,
            initialText: PresetMessageModel.defaultMandarinCoffeeMessage,
          );
          ctrl.addPresetMessageAfter(
            1,
            initialText: 'Hydrate with 400 ml water before breakfast.',
          );
          expect(await ctrl.savePresetMessage(), isTrue);

          // Initially preset 0 is Active, and presets 1 & 2 are Archived.
          expect(ctrl.activePresetIndex, 0);
          expect(ctrl.archivedPresetIndices, <int>[1, 2]);
          expect(
            ctrl.activeSavedMessage,
            PresetMessageModel.defaultEnglishCoffeeMessage,
          );
          expect(ctrl.activeAlarmMessages.length, 1);

          // Set preset 1 (Mandarin) as Active -> only preset 1 is active; 0 & 2 are archived.
          expect(await ctrl.setActivePresetAt(1), isTrue);
          expect(ctrl.activePresetIndex, 1);
          expect(ctrl.isEntrySavedAndActive(1), isTrue);
          expect(ctrl.isEntrySavedAndActive(0), isFalse);
          expect(ctrl.isEntrySavedAndActive(2), isFalse);
          expect(ctrl.archivedPresetIndices, <int>[0, 2]);
          expect(
            ctrl.activeSavedMessage,
            PresetMessageModel.defaultMandarinCoffeeMessage,
          );
          expect(
            ctrl.activeAlarmMessages,
            <String>[PresetMessageModel.defaultMandarinCoffeeMessage],
          );

          // Markdown frontmatter records active_index: 1.
          expect(
            PresetMarkdownCodec.parseActiveIndex(
              bridge.simulatedMarkdownContent ?? '',
            ),
            1,
          );

          // Alarm sequencer speaks ONLY the single Active preset (Mandarin).
          final sequencer = AlarmSequencerController(
            bridge: bridge,
            pauseScheduler: (_, _) async {},
          );
          bridge.eventTrace.clear();
          await sequencer.triggerAlarm(
            presetMessage: ctrl.activeSavedMessage,
            presetMessages: ctrl.activeAlarmMessages,
            maxSpokenLoopsForTesting: 1,
          );
          expect(
            bridge.eventTrace,
            contains('bundled:assets/audio/preset_zh_kore.wav:wait=true'),
          );
          expect(
            bridge.eventTrace,
            isNot(
              contains('bundled:assets/audio/preset_en_kore.wav:wait=true'),
            ),
          );
          sequencer.dispose();

          // Reload in a fresh controller -> activePresetIndex == 1 is preserved.
          final reloaded = PresetMessageController(bridge: bridge);
          await reloaded.initialize();
          expect(reloaded.activePresetIndex, 1);
          expect(
            reloaded.activeSavedMessage,
            PresetMessageModel.defaultMandarinCoffeeMessage,
          );
          expect(reloaded.archivedPresetIndices, <int>[0, 2]);

          // Deleting archived index 0 shifts Mandarin active preset from index 1 -> 0 cleanly!
          reloaded.deletePresetMessageAt(0);
          expect(reloaded.activePresetIndex, 0);
          expect(
            reloaded.draftMessage,
            PresetMessageModel.defaultMandarinCoffeeMessage,
          );

          ctrl.dispose();
          reloaded.dispose();
        },
      );

      testWidgets(
        'homescreen shows only 1 active Preset Spoken Reminder Message textbox with Set Active below it and nests saved extras under Archived Preset Reminders',
        (WidgetTester tester) async {
          final bridge = FakeVoicePlatformBridge();
          final ctrl = PresetMessageController(bridge: bridge);
          await ctrl.initialize();
          ctrl.addPresetMessageAfter(
            0,
            initialText: PresetMessageModel.defaultMandarinCoffeeMessage,
          );
          ctrl.addPresetMessageAfter(
            1,
            initialText: 'Open curtains for morning sunlight before coffee.',
          );
          await ctrl.savePresetMessage();

          await tester.pumpWidget(RousegridApp(controller: ctrl));
          await tester.pumpAndSettle();

          // Homescreen has zero preset message textboxes; preset controls are integrated inside Edit Alarm.
          final activeField = find.byKey(const Key('preset_message_textfield'));
          expect(activeField, findsNothing);

          final editAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
          await tester.ensureVisible(editAlarmBtn);
          await tester.tap(editAlarmBtn);
          await tester.pumpAndSettle();

          // 1. Only ONE Preset Spoken Reminder Message textbox is rendered at top level in Edit Alarm!
          await tester.ensureVisible(activeField);
          await tester.pumpAndSettle();
          expect(activeField, findsOneWidget);
          expect(
            find.byKey(const Key('preset_message_textfield_1')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('preset_message_textfield_2')),
            findsNothing,
          );

          // 2. "Set Active" button is rendered directly below the active textbox (>= 48 dp).
          final setActive0 = find.byKey(
            const Key('set_active_preset_button_0'),
          );
          await tester.ensureVisible(setActive0);
          expect(setActive0, findsOneWidget);
          expect(find.text('Set Active'), findsOneWidget);
          expect(tester.getSize(setActive0).height, greaterThanOrEqualTo(48));
          expect(
            tester.getTopLeft(setActive0).dy,
            greaterThan(tester.getTopLeft(activeField).dy),
          );

          // 3. "Archived Preset Reminders" button nests the other 2 saved presets.
          final archivedBtn = find.byKey(
            const Key('archived_preset_reminders_button'),
          );
          await tester.ensureVisible(archivedBtn);
          expect(archivedBtn, findsOneWidget);
          expect(find.text('Archived Preset Reminders'), findsOneWidget);

          // Tap "Archived Preset Reminders" to expand nested archived presets.
          await tester.tap(archivedBtn);
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('archived_preset_reminders_panel')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('preset_message_textfield_1')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('preset_message_textfield_2')),
            findsOneWidget,
          );

          // 4. Tap "Set Active" on archived Mandarin preset (#1) -> promotes it to single
          // homescreen Active preset and collapses archived panel back off the homescreen!
          final setActive1 = find.byKey(
            const Key('set_active_preset_button_1'),
          );
          await tester.ensureVisible(setActive1);
          await tester.tap(setActive1);
          await tester.pumpAndSettle();

          expect(ctrl.activePresetIndex, 1);
          expect(
            ctrl.activeSavedMessage,
            PresetMessageModel.defaultMandarinCoffeeMessage,
          );
          expect(
            find.byKey(const Key('archived_preset_reminders_panel')),
            findsNothing,
          );
          final updatedHomescreenTextField = tester.widget<TextField>(
            find.byKey(const Key('preset_message_textfield')),
          );
          expect(
            updatedHomescreenTextField.controller?.text,
            PresetMessageModel.defaultMandarinCoffeeMessage,
          );

          ctrl.dispose();
        },
      );
    },
  );
}
