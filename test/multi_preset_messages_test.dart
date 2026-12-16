import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_chime_generator.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 7 of 14 — Multi-Textbox Preset Spoken Reminder Messages (Add & Delete)', () {
    test('controller adds, deletes, validates, persists, and reloads multiple preset messages', () async {
      final bridge = FakeVoicePlatformBridge();
      final ctrl = PresetMessageController(bridge: bridge);
      await ctrl.initialize();

      expect(ctrl.draftEntries.length, 1);
      // Deleting index 0 when only 1 textbox exists is safely ignored.
      ctrl.deletePresetMessageAt(0);
      expect(ctrl.draftEntries.length, 1);

      // Add 2nd textbox -> leaving it empty fails save validation cleanly.
      ctrl.addPresetMessageAfter(0);
      expect(ctrl.draftEntries.length, 2);
      expect(await ctrl.savePresetMessage(), isFalse);
      expect(
        ctrl.validationError,
        contains('tap Delete to remove this textbox'),
      );

      // Populate 2nd textbox with Mandarin preset and 3rd textbox with custom English reminder.
      ctrl.updateDraftMessageAt(
        1,
        PresetMessageModel.defaultMandarinCoffeeMessage,
      );
      ctrl.addPresetMessageAfter(
        1,
        initialText: 'Drink 500 ml of water before checking email.',
      );
      expect(ctrl.draftEntries.length, 3);

      // Delete middle (index 1) textbox -> leaves 2 messages intact.
      ctrl.deletePresetMessageAt(1);
      expect(ctrl.draftEntries.length, 2);
      expect(
        ctrl.draftEntries[1].text,
        'Drink 500 ml of water before checking email.',
      );

      expect(await ctrl.savePresetMessage(), isTrue);
      expect(ctrl.savedMessages.length, 2);

      // Reload in a brand-new controller to verify multi-message persistence.
      final reloaded = PresetMessageController(bridge: bridge);
      await reloaded.initialize();
      expect(reloaded.savedMessages, [
        PresetMessageModel.defaultEnglishCoffeeMessage,
        'Drink 500 ml of water before checking email.',
      ]);
      expect(reloaded.draftEntries.length, 2);
      ctrl.dispose();
      reloaded.dispose();
    });

    test('AlarmSequencerController speaks all saved preset messages in order during each cycle', () async {
      final bridge = FakeVoicePlatformBridge();
      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (d, _) async {
          bridge.eventTrace.add('pause:${d.inMilliseconds}ms');
        },
      );

      await alarm.triggerAlarm(
        presetMessages: [
          PresetMessageModel.defaultEnglishCoffeeMessage,
          PresetMessageModel.defaultMandarinCoffeeMessage,
        ],
        maxSpokenLoopsForTesting: 1,
      );

      final tone1Len = AlarmChimeGenerator.buildFirstNonVerbalToneWav().length;
      final tone2Len = AlarmChimeGenerator.buildSecondNonVerbalToneWav().length;
      expect(
        bridge.eventTrace,
        equals([
          'wavBytes:$tone1Len:wait=true',
          'wavBytes:$tone2Len:wait=true',
          'wavBytes:$tone1Len:wait=true',
          'wavBytes:$tone2Len:wait=true',
          'pause:2000ms',
          'bundled:assets/audio/preset_en_kore.wav:wait=true',
          'pause:350ms',
          'bundled:assets/audio/preset_zh_kore.wav:wait=true',
          'stopPlayback',
        ]),
      );
      alarm.dispose();
    });

    testWidgets(
      'UI shows Add below 1st textbox, shows Add + Delete side-by-side below 2nd+ textboxes, and deletes cleanly',
      (tester) async {
        final bridge = FakeVoicePlatformBridge();
        final ctrl = PresetMessageController(bridge: bridge);
        await ctrl.initialize();

        await tester.pumpWidget(RousegridApp(controller: ctrl));
        await tester.pumpAndSettle();

        // Preset editor lives inside 'Edit Alarm'.
        expect(find.byKey(const Key('preset_message_textfield')), findsNothing);
        final editAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
        await tester.ensureVisible(editAlarmBtn);
        await tester.tap(editAlarmBtn);
        await tester.pumpAndSettle();

        final firstField = find.byKey(const Key('preset_message_textfield'));
        final add0 = find.byKey(const Key('add_preset_message_button_0'));
        await tester.ensureVisible(firstField);
        expect(firstField, findsOneWidget);
        await tester.ensureVisible(add0);
        expect(add0, findsOneWidget);
        expect(tester.getSize(add0).height, greaterThanOrEqualTo(48));
        // 1st textbox does NOT render a Delete button.
        expect(
          find.byKey(const Key('delete_preset_message_button_0')),
          findsNothing,
        );

        // Tap Add below 1st textbox -> creates 2nd textbox with Add and Delete next to each other.
        await tester.tap(add0);
        await tester.pumpAndSettle();

        final secondField = find.byKey(const Key('preset_message_textfield_1'));
        final add1 = find.byKey(const Key('add_preset_message_button_1'));
        final del1 = find.byKey(const Key('delete_preset_message_button_1'));
        await tester.ensureVisible(add1);
        expect(secondField, findsOneWidget);
        expect(add1, findsOneWidget);
        expect(del1, findsOneWidget);
        expect(tester.getSize(del1).height, greaterThanOrEqualTo(48));
        final add1TopLeft = tester.getTopLeft(add1);
        final del1TopLeft = tester.getTopLeft(del1);
        expect(
          del1TopLeft.dy > add1TopLeft.dy ||
              (del1TopLeft.dy == add1TopLeft.dy &&
                  del1TopLeft.dx > add1TopLeft.dx),
          isTrue,
        );

        // Type in 2nd textbox and save both messages.
        await tester.ensureVisible(secondField);
        await tester.enterText(
          secondField,
          '早上好。刚睡醒请先不要喝咖啡，先喝一杯温水。',
        );
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const Key('save_preset_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        // After saving, only the single Active preset remains visible at top level in Edit Alarm,
        // and the 2nd saved preset is nested under 'Archived Preset Reminders'.
        expect(secondField, findsNothing);

        final archivedBtn = find.byKey(
          const Key('archived_preset_reminders_button'),
        );
        await tester.ensureVisible(archivedBtn);
        await tester.tap(archivedBtn);
        await tester.pumpAndSettle();
        expect(secondField, findsOneWidget);

        // Tap Delete next to Add on archived 2nd textbox -> removes 2nd textbox cleanly.
        await tester.ensureVisible(del1);
        await tester.tap(del1);
        await tester.pumpAndSettle();

        expect(secondField, findsNothing);
        expect(del1, findsNothing);
        expect(firstField, findsOneWidget);

        // Close Edit Alarm and verify homescreen active summary card remains intact.
        final closeBtn = find.byKey(
          const Key('close_edit_calendar_event_button'),
        );
        await tester.ensureVisible(closeBtn);
        await tester.tap(closeBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('saved_message_summary_text')),
          findsOneWidget,
        );
        ctrl.dispose();
      },
    );
  });
}
