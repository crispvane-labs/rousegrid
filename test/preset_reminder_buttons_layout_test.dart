import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 5 Item 4 of 6 — Preset Spoken Reminder Message Buttons Cleanup & Layout',
    () {
      testWidgets(
        'deletes English Coffee Reminder and Mandarin buttons, moves Clear Text next to Set Active, and adds Save next to Clear Text to save Preset Spoken Reminder Message',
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

          final editAlarmBtn = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmBtn);
          await tester.pumpAndSettle();
          await tester.tap(editAlarmBtn);
          await tester.pumpAndSettle();

          // 1. Removed quick-preset chips do not exist anywhere in Edit Alarm.
          expect(find.byKey(const Key('preset_chip_english')), findsNothing);
          expect(find.byKey(const Key('preset_chip_mandarin')), findsNothing);
          expect(find.byKey(const Key('preset_chip_clear')), findsNothing);
          expect(find.text('English Coffee Reminder'), findsNothing);
          expect(find.text('中文早起提醒 (Mandarin)'), findsNothing);

          // 2. Below Preset Spoken Reminder Message textbox: Set Active -> Clear Text -> Save.
          final textField = find.byKey(const Key('preset_message_textfield'));
          final setActiveBtn = find.byKey(
            const Key('set_active_preset_button_0'),
          );
          final clearTextBtn = find.byKey(
            const Key('clear_preset_text_button_0'),
          );
          final saveEntryBtn = find.byKey(
            const Key('save_preset_entry_button_0'),
          );

          await tester.ensureVisible(setActiveBtn);
          await tester.pumpAndSettle();

          expect(textField, findsOneWidget);
          expect(setActiveBtn, findsOneWidget);
          expect(clearTextBtn, findsOneWidget);
          expect(saveEntryBtn, findsOneWidget);

          // Verify >= 48 dp WCAG 2.2 AA touch targets and left-to-right ordering below textbox.
          expect(tester.getSize(setActiveBtn).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(clearTextBtn).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(saveEntryBtn).height, greaterThanOrEqualTo(48));

          final fieldRect = tester.getRect(textField);
          final setActiveRect = tester.getRect(setActiveBtn);
          final clearRect = tester.getRect(clearTextBtn);
          final saveRect = tester.getRect(saveEntryBtn);

          expect(setActiveRect.top, greaterThanOrEqualTo(fieldRect.bottom));
          expect(setActiveRect.left, lessThan(clearRect.left));
          expect(clearRect.left, lessThan(saveRect.left));

          // 3. Tap Clear Text -> empties the Preset Spoken Reminder Message textbox.
          await tester.tap(clearTextBtn);
          await tester.pumpAndSettle();
          expect(controller.draftEntries[0].text, isEmpty);

          // 4. Enter a new spoken reminder and tap Save next to Clear Text -> persists locally & to Markdown.
          const newReminder =
              'Do not touch coffee yet — drink warm water first.';
          await tester.enterText(textField, newReminder);
          await tester.pumpAndSettle();

          await tester.tap(saveEntryBtn);
          await tester.pumpAndSettle();

          expect(controller.activeSavedMessage, newReminder);
          expect(controller.savedMessages, <String>[newReminder]);

          // Reload in a fresh controller to confirm persistence.
          final reloaded = PresetMessageController(bridge: bridge);
          await reloaded.initialize();
          expect(reloaded.activeSavedMessage, newReminder);

          controller.dispose();
          reloaded.dispose();
        },
      );
    },
  );
}
