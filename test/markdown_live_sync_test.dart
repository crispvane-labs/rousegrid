import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/interop/preset_markdown_codec.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 13 of 14 — Markdown Notes Folder & Sub-Second Bidirectional Live Sync', () {
    test('PresetMarkdownCodec serializes and parses Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md losslessly across bullets, numbered lists, and plain paragraphs', () {
      expect(
        PresetMarkdownCodec.canonicalDocumentTitle,
        'Rousegrid_Alarm_Preset_Spoken_Reminder_Message',
      );
      expect(
        PresetMarkdownCodec.canonicalFileName,
        'Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md',
      );
      expect(PresetMarkdownCodec.livePollIntervalMs, lessThan(1000));

      final serialized = PresetMarkdownCodec.serializeMessages(
        const <String>[
          'Do not drink coffee first thing — drink water first #morning',
          '刚睡醒请先不要喝咖啡，先喝一杯温水。',
        ],
        updatedAt: DateTime.utc(2026, 12, 16, 6, 20),
      );
      expect(
        serialized,
        contains('title: Rousegrid_Alarm_Preset_Spoken_Reminder_Message'),
      );
      expect(
        serialized,
        contains('# Rousegrid_Alarm_Preset_Spoken_Reminder_Message'),
      );

      final parsed = PresetMarkdownCodec.parseMessages(serialized);
      expect(parsed, <String>[
        'Do not drink coffee first thing — drink water first #morning',
        '刚睡醒请先不要喝咖啡，先喝一杯温水。',
      ]);

      // Also parses human-written plain paragraphs edited in Cloud Drive / Obsidian / Docs.
      const plainEdited = '''
# Rousegrid_Alarm_Preset_Spoken_Reminder_Message

Drink 300ml water immediately after turning off the alarm.

Stretch shoulders for thirty seconds before entering the kitchen.
''';
      expect(PresetMarkdownCodec.parseMessages(plainEdited), <String>[
        'Drink 300ml water immediately after turning off the alarm.',
        'Stretch shoulders for thirty seconds before entering the kitchen.',
      ]);
    });

    testWidgets(
      'saves preset messages to Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md in default Documents folder, switches to Cloud Drive folder, and live-syncs external Markdown edits bidirectionally (<1s polling)',
      (WidgetTester tester) async {
        final bridge = FakeVoicePlatformBridge();
        final controller = PresetMessageController(bridge: bridge);
        await controller.initialize();

        await tester.pumpWidget(RousegridApp(controller: controller));
        await tester.pumpAndSettle();

        // Batch 6 Item 14/17: Markdown Notes Folder & Live Sync is removed from homescreen and lives in Settings.
        expect(find.byKey(const Key('markdown_live_sync_card')), findsNothing);
        expect(find.text('Markdown Notes Folder & Live Sync'), findsNothing);

        // Open Settings -> Markdown Notes Folder & Live Sync.
        await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
        await tester.pumpAndSettle();

        final settingsScrollable = find.descendant(
          of: find.byKey(const Key('rousegrid_unified_settings_screen')),
          matching: find.byType(Scrollable),
        );
        final mdSectionBtn = find.byKey(
          const Key(
            'settings_section_button_markdown_notes_folder_and_live_sync',
          ),
        );
        await tester.scrollUntilVisible(
          mdSectionBtn,
          150,
          scrollable: settingsScrollable,
        );
        await tester.ensureVisible(mdSectionBtn);
        await tester.tap(mdSectionBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('settings_markdown_folder_text')),
          findsOneWidget,
        );
        expect(
          find.text(
            'Folder: Documents (Default Device Documents Folder)',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Rousegrid_Alarm_Preset_Spoken_Reminder_Message.md',
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('500 ms / < 1s polling'),
          findsOneWidget,
        );

        // 1. App -> Markdown push: save 2 preset messages in Rousegrid and verify Markdown file updated.
        controller.updateDraftMessageAt(
          0,
          'Drink water before coffee #morning',
        );
        controller.addPresetMessageAfter(
          0,
          initialText: 'Open curtains for natural sunlight',
        );
        await controller.savePresetMessage();
        await tester.pumpAndSettle();

        expect(bridge.markdownWriteCalls, greaterThanOrEqualTo(1));
        expect(
          PresetMarkdownCodec.parseMessages(bridge.simulatedMarkdownContent!),
          <String>[
            'Drink water before coffee #morning',
            'Open curtains for natural sunlight',
          ],
        );

        // 2. Choose Cloud Drive folder (Google Drive) with an existing Markdown file -> bidirectional pull!
        bridge.simulatedPickedCloudFolderLabel =
            'Google Drive: My Drive/Rousegrid';
        bridge.simulatedPickedCloudExistingMarkdown = '''
---
title: Rousegrid_Alarm_Preset_Spoken_Reminder_Message
---

# Rousegrid_Alarm_Preset_Spoken_Reminder_Message

- Cloud synced reminder one: hydrate first
- Cloud synced reminder two: skip espresso
- Cloud synced reminder three: check posture
''';

        final chooseBtn = find.byKey(
          const Key('settings_markdown_choose_folder_button'),
        );
        await tester.ensureVisible(chooseBtn);
        await tester.tap(chooseBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('Folder: Google Drive: My Drive/Rousegrid'),
          findsOneWidget,
        );
        expect(controller.savedMessages.length, 3);
        expect(controller.draftEntries.length, 3);
        expect(
          controller.savedMessages.first,
          'Cloud synced reminder one: hydrate first',
        );

        // 3. External sub-second (<1s / 500ms) live poll detects Cloud Drive edit and updates UI textboxes live!
        bridge.emitSimulatedExternalMarkdownEdit('''
# Rousegrid_Alarm_Preset_Spoken_Reminder_Message

- Updated externally in Google Drive under 1 second!
''');
        await tester.pumpAndSettle();

        expect(controller.savedMessages, <String>[
          'Updated externally in Google Drive under 1 second!',
        ]);
        expect(controller.draftEntries.length, 1);
        expect(
          controller.draftEntries.first.text,
          'Updated externally in Google Drive under 1 second!',
        );
        expect(
          find.byKey(const Key('saved_message_summary_text')),
          findsNothing,
        );

        // 4. Reset back to default device Documents folder.
        final resetBtn = find.byKey(
          const Key('settings_markdown_reset_folder_button'),
        );
        await tester.ensureVisible(resetBtn);
        await tester.tap(resetBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('Folder: Documents (Default Device Documents Folder)'),
          findsOneWidget,
        );
        expect(controller.markdownSyncStatus.isCustomFolder, isFalse);
      },
    );
  });
}
