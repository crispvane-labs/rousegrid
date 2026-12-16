import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/theme/rousegrid_monochrome_theme.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 6 Item 12 of 17 — Mutually Exclusive Most-Recently-Tapped Buttons in Preset Spoken Reminder Message & Archived Preset Reminders',
    () {
      void expectInverted(ButtonStyleButton btn, {required bool isLight}) {
        final bg = btn.style!.backgroundColor!.resolve(const <WidgetState>{});
        final fg = btn.style!.foregroundColor!.resolve(const <WidgetState>{});
        expect(
          bg,
          isLight
              ? RousegridMonochromeTheme.pureBlack
              : RousegridMonochromeTheme.pureWhite,
        );
        expect(
          fg,
          isLight
              ? RousegridMonochromeTheme.pureWhite
              : RousegridMonochromeTheme.pureBlack,
        );
      }

      void expectInactive(ButtonStyleButton btn, {required bool isLight}) {
        final bg = btn.style!.backgroundColor!.resolve(const <WidgetState>{});
        final fg = btn.style!.foregroundColor!.resolve(const <WidgetState>{});
        expect(
          bg,
          isLight
              ? RousegridMonochromeTheme.pureWhite
              : RousegridMonochromeTheme.pureBlack,
        );
        expect(
          fg,
          isLight
              ? RousegridMonochromeTheme.pureBlack
              : RousegridMonochromeTheme.pureWhite,
        );
      }

      testWidgets(
        'only the most recently tapped button stays inverted across Set Active, Clear Text, Save, +Add and inside Archived Preset Reminders (Light & Dark Mode)',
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
          await ctrl.setThemeModeName('light');

          await tester.pumpWidget(RousegridApp(controller: ctrl));
          await tester.pumpAndSettle();

          final editAlarmBtn = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmBtn);
          await tester.tap(editAlarmBtn);
          await tester.pumpAndSettle();

          final setActive0 = find.byKey(
            const Key('set_active_preset_button_0'),
          );
          final clear0 = find.byKey(const Key('clear_preset_text_button_0'));
          final save0 = find.byKey(const Key('save_preset_entry_button_0'));
          final add0 = find.byKey(const Key('add_preset_message_button_0'));

          // 1. Tap Clear Text -> Clear Text becomes inverted; Set Active, Save, +Add become inactive.
          await tester.ensureVisible(clear0);
          await tester.tap(clear0);
          await tester.pumpAndSettle();

          expectInverted(tester.widget<ButtonStyleButton>(clear0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(setActive0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(save0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(add0), isLight: true);

          // Re-enter valid text, then tap Save -> Save becomes inverted; Clear Text, Set Active, +Add become inactive.
          final primaryField = find.byKey(
            const Key('preset_message_textfield'),
          );
          await tester.enterText(primaryField, 'Drink water before coffee.');
          await tester.pumpAndSettle();

          await tester.ensureVisible(save0);
          await tester.tap(save0);
          await tester.pumpAndSettle();

          expectInverted(tester.widget<ButtonStyleButton>(save0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(clear0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(setActive0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(add0), isLight: true);

          // 2. Tap +Add -> +Add becomes inverted; Save, Clear Text, Set Active become inactive.
          await tester.ensureVisible(add0);
          await tester.tap(add0);
          await tester.pumpAndSettle();

          expectInverted(tester.widget<ButtonStyleButton>(add0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(save0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(clear0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(setActive0), isLight: true);

          // 3. Tap Set Active -> Set Active becomes inverted; +Add, Save, Clear Text become inactive.
          await tester.ensureVisible(setActive0);
          await tester.tap(setActive0);
          await tester.pumpAndSettle();

          expectInverted(tester.widget<ButtonStyleButton>(setActive0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(add0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(save0), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(clear0), isLight: true);

          // 4. Archived Preset Reminders is already expanded after tapping +Add above;
          // tap top-row Add, then archived Save, then verify mutual exclusivity in Light & Dark Mode.
          final topAdd = find.byKey(
            const Key('archived_presets_top_add_button'),
          );
          await tester.ensureVisible(topAdd);
          await tester.tap(topAdd);
          await tester.pumpAndSettle();

          final archivedSave1 = find.byKey(
            const Key('save_preset_entry_button_1'),
          );
          final archivedSetActive1 = find.byKey(
            const Key('set_active_preset_button_1'),
          );
          final archivedDelete1 = find.byKey(
            const Key('delete_preset_message_button_1'),
          );

          expectInverted(tester.widget<ButtonStyleButton>(topAdd), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(archivedSave1), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(archivedSetActive1), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(archivedDelete1), isLight: true);

          // Enter text in archived #1 and tap its Save -> archived Save inverts, topAdd reverts to inactive.
          final archivedField1 = find.byKey(
            const Key('preset_message_textfield_1'),
          );
          await tester.ensureVisible(archivedField1);
          await tester.enterText(archivedField1, 'Take morning vitamins.');
          await tester.pumpAndSettle();

          await tester.ensureVisible(archivedSave1);
          await tester.tap(archivedSave1);
          await tester.pumpAndSettle();

          expectInverted(tester.widget<ButtonStyleButton>(archivedSave1), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(topAdd), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(archivedSetActive1), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(archivedDelete1), isLight: true);

          // Flip to Dark Mode -> archivedSave1 dynamically turns white bg + black text, others stay black bg + white text.
          await ctrl.setThemeModeName('dark');
          await tester.pumpAndSettle();

          expectInverted(tester.widget<ButtonStyleButton>(archivedSave1), isLight: false);
          expectInactive(tester.widget<ButtonStyleButton>(topAdd), isLight: false);
          expectInactive(tester.widget<ButtonStyleButton>(archivedSetActive1), isLight: false);
          expectInactive(tester.widget<ButtonStyleButton>(archivedDelete1), isLight: false);

          ctrl.dispose();
        },
      );
    },
  );
}
