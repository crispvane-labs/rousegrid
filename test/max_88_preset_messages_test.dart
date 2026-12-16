import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/interop/preset_markdown_codec.dart';
import 'package:rousegrid/src/interop/rousegrid_portability_codec.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Item 5 of 10 — Maximum of 88 Preset Spoken Reminder Messages', () {
    test(
      'allows setting and saving up to 88 preset messages and blocks adding an 89th across controller, Markdown sync, and JSON import',
      () async {
        expect(PresetMessageModel.maxPresetMessages, 88);

        final bridge = FakeVoicePlatformBridge();
        final ctrl = PresetMessageController(bridge: bridge);
        await ctrl.initialize();

        expect(ctrl.draftEntries.length, 1);
        expect(ctrl.isAtMaxPresetMessages, isFalse);

        // Add 87 more valid presets -> reaches exactly 88.
        for (int i = 1; i < 88; i++) {
          final id = ctrl.addPresetMessageAfter(
            ctrl.draftEntries.length - 1,
            initialText: 'Hydrate reminder #${i + 1}: drink water first.',
          );
          expect(id, isNotNull);
        }

        expect(ctrl.draftEntries.length, 88);
        expect(ctrl.isAtMaxPresetMessages, isTrue);
        expect(await ctrl.savePresetMessage(), isTrue);
        expect(ctrl.savedMessages.length, 88);

        // Attempting to add an 89th preset returns null, keeps count at 88, and warns.
        final blocked89 = ctrl.addPresetMessageAfter(
          87,
          initialText: '89th reminder should be blocked.',
        );
        expect(blocked89, isNull);
        expect(ctrl.draftEntries.length, 88);
        expect(ctrl.statusIsWarning, isTrue);
        expect(
          ctrl.statusBanner,
          contains(
            'Only a maximum of 88 Preset Spoken Reminder Messages can be set and saved.',
          ),
        );

        // Deleting 1 archived preset drops to 87 and allows adding back up to 88.
        ctrl.deletePresetMessageAt(87);
        expect(ctrl.draftEntries.length, 87);
        expect(ctrl.isAtMaxPresetMessages, isFalse);

        final reAdded88 = ctrl.addPresetMessageAfter(
          86,
          initialText: 'Restored 88th water reminder.',
        );
        expect(reAdded88, isNotNull);
        expect(ctrl.draftEntries.length, 88);
        expect(await ctrl.savePresetMessage(), isTrue);

        // Markdown parser caps >88 lines to 88 safely.
        final oversizedMd = List<String>.generate(
          105,
          (i) => '- Markdown reminder item ${i + 1}',
        ).join('\n');
        final parsedMd = PresetMarkdownCodec.parseMessages(oversizedMd);
        expect(parsedMd.length, 88);

        // JSON backup import rejects >88 preset messages cleanly.
        final oversizedBackupJson = jsonEncode(<String, dynamic>{
          'schemaVersion': 1,
          'presetMessages': List<String>.generate(
            89,
            (i) => 'Imported reminder ${i + 1}',
          ),
        });
        expect(
          () => RousegridPortabilityCodec.decodeImportPayload(
            oversizedBackupJson,
          ),
          throwsA(isA<FormatException>()),
        );

        ctrl.dispose();
      },
    );

    testWidgets(
      'UI displays N / 88 presets counter, disables Add button at 88 / 88, and re-enables Add when an archived preset is deleted',
      (WidgetTester tester) async {
        final bridge = FakeVoicePlatformBridge();
        final ctrl = PresetMessageController(bridge: bridge);
        await ctrl.initialize();

        for (int i = 1; i < 88; i++) {
          ctrl.addPresetMessageAfter(
            ctrl.draftEntries.length - 1,
            initialText: 'Morning water check #${i + 1}',
          );
        }
        await ctrl.savePresetMessage();

        await tester.pumpWidget(RousegridApp(controller: ctrl));
        await tester.pumpAndSettle();

        final editAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
        await tester.ensureVisible(editAlarmBtn);
        await tester.tap(editAlarmBtn);
        await tester.pumpAndSettle();

        final add0 = find.byKey(const Key('add_preset_message_button_0'));
        await tester.ensureVisible(add0);
        await tester.pumpAndSettle();

        expect(find.textContaining('88 / 88 presets'), findsOneWidget);
        expect(
          find.byKey(const Key('max_preset_messages_limit_note_0')),
          findsOneWidget,
        );

        // Primary Add button is disabled at 88 / 88.
        final ButtonStyleButton addBtnWidgetAt88 =
            tester.widget<ButtonStyleButton>(add0);
        expect(addBtnWidgetAt88.onPressed, isNull);

        // Open Archived Preset Reminders (87 archived), delete #1 -> drops to 87 / 88 and re-enables Add!
        final archivedBtn = find.byKey(
          const Key('archived_preset_reminders_button'),
        );
        await tester.ensureVisible(archivedBtn);
        await tester.tap(archivedBtn);
        await tester.pumpAndSettle();

        final del1 = find.byKey(const Key('delete_preset_message_button_1'));
        await tester.ensureVisible(del1);
        await tester.tap(del1);
        await tester.pumpAndSettle();

        expect(ctrl.draftEntries.length, 87);
        final ButtonStyleButton addBtnWidgetAt87 =
            tester.widget<ButtonStyleButton>(add0);
        expect(addBtnWidgetAt87.onPressed, isNotNull);

        ctrl.dispose();
      },
    );
  });
}
