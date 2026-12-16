import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/theme/rousegrid_monochrome_theme.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 3 Item 1 of 2 — Global Post-Tap Button Monochrome Inversion (Light & Dark Mode)',
    () {
      void expectInvertedForLightMode(ButtonStyleButton button) {
        expect(
          button.style!.backgroundColor!.resolve(const <WidgetState>{}),
          RousegridMonochromeTheme.pureBlack,
        );
        expect(
          button.style!.foregroundColor!.resolve(const <WidgetState>{}),
          RousegridMonochromeTheme.pureWhite,
        );
      }

      void expectInvertedForDarkMode(ButtonStyleButton button) {
        expect(
          button.style!.backgroundColor!.resolve(const <WidgetState>{}),
          RousegridMonochromeTheme.pureWhite,
        );
        expect(
          button.style!.foregroundColor!.resolve(const <WidgetState>{}),
          RousegridMonochromeTheme.pureBlack,
        );
      }

      testWidgets(
        'tapping buttons across Homescreen, Edit Alarm, Settings, and Number Pad turns them to black background + white text in Light Mode and white background + black text in Dark Mode',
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

          // 1. Homescreen button: Sync Now (Arm +1 Min Quick Test removed in Batch 6 Item 10/17)
          expect(
            find.byKey(const Key('quick_arm_next_minute_button')),
            findsNothing,
          );
          final syncNowFinder = find.byKey(
            const Key('markdown_sync_now_button'),
          );
          await tester.ensureVisible(syncNowFinder);
          await tester.pumpAndSettle();

          final idleSyncNow = tester.widget<ButtonStyleButton>(syncNowFinder);
          expect(
            idleSyncNow.style!.backgroundColor!.resolve(const <WidgetState>{}),
            RousegridMonochromeTheme.pureWhite,
          );
          expect(
            idleSyncNow.style!.foregroundColor!.resolve(const <WidgetState>{}),
            RousegridMonochromeTheme.pureBlack,
          );

          await tester.tap(syncNowFinder);
          await tester.pumpAndSettle();
          expectInvertedForLightMode(
            tester.widget<ButtonStyleButton>(syncNowFinder),
          );

          // Switch to Dark Mode -> dynamically turns white background + black text
          await ctrl.setThemeModeName('dark');
          await tester.pumpAndSettle();
          expectInvertedForDarkMode(
            tester.widget<ButtonStyleButton>(syncNowFinder),
          );

          // Switch back to Light Mode -> dynamically turns black background + white text
          await ctrl.setThemeModeName('light');
          await tester.pumpAndSettle();
          expectInvertedForLightMode(
            tester.widget<ButtonStyleButton>(syncNowFinder),
          );

          // 2. Open Edit Alarm -> verify Edit Alarm button, search operator ActionChip, Clear Text, Save, and Save Preset Message
          final editAlarmFinder = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmFinder);
          await tester.tap(editAlarmFinder);
          await tester.pumpAndSettle();

          final toggleOperatorsFinder = find.byKey(
            const Key('toggle_preset_search_operators_button'),
          );
          await tester.ensureVisible(toggleOperatorsFinder);
          await tester.pumpAndSettle();
          await tester.tap(toggleOperatorsFinder);
          await tester.pumpAndSettle();

          final operatorChipFinder = find.byKey(
            const Key('preset_search_operator_chip_AND'),
          );
          await tester.ensureVisible(operatorChipFinder);
          await tester.pumpAndSettle();

          await tester.tap(operatorChipFinder);
          await tester.pumpAndSettle();

          final ActionChip tappedChipLight = tester.widget<ActionChip>(
            operatorChipFinder,
          );
          expect(
            tappedChipLight.color!.resolve(const <WidgetState>{}),
            RousegridMonochromeTheme.pureBlack,
          );
          expect(
            (tappedChipLight.label as Text).style?.color,
            RousegridMonochromeTheme.pureWhite,
          );

          // Clear search filter so active preset textbox & its buttons stay visible.
          final clearSearchFinder = find.byKey(
            const Key('clear_preset_search_button'),
          );
          await tester.ensureVisible(clearSearchFinder);
          await tester.pumpAndSettle();
          await tester.tap(clearSearchFinder);
          await tester.pumpAndSettle();

          final entrySaveFinder = find.byKey(
            const Key('save_preset_entry_button_0'),
          );
          await tester.ensureVisible(entrySaveFinder);
          await tester.pumpAndSettle();
          await tester.tap(entrySaveFinder);
          await tester.pumpAndSettle();
          expectInvertedForLightMode(
            tester.widget<ButtonStyleButton>(entrySaveFinder),
          );

          final savePresetFinder = find.byKey(const Key('save_preset_button'));
          await tester.ensureVisible(savePresetFinder);
          await tester.pumpAndSettle();
          await tester.tap(savePresetFinder);
          await tester.pumpAndSettle();
          expectInvertedForLightMode(
            tester.widget<ButtonStyleButton>(savePresetFinder),
          );

          // Flip to Dark Mode while Edit Alarm is open -> chip, Save, and Save Preset Message invert to white bg + black text
          await ctrl.setThemeModeName('dark');
          await tester.pumpAndSettle();
          final ActionChip tappedChipDark = tester.widget<ActionChip>(
            operatorChipFinder,
          );
          expect(
            tappedChipDark.color!.resolve(const <WidgetState>{}),
            RousegridMonochromeTheme.pureWhite,
          );
          expect(
            (tappedChipDark.label as Text).style?.color,
            RousegridMonochromeTheme.pureBlack,
          );
          expectInvertedForDarkMode(
            tester.widget<ButtonStyleButton>(entrySaveFinder),
          );
          expectInvertedForDarkMode(
            tester.widget<ButtonStyleButton>(savePresetFinder),
          );

          // Close Edit Alarm -> verify Edit Alarm button on Homescreen also stayed inverted in Dark Mode
          final closeEditFinder = find.byKey(
            const Key('close_edit_calendar_event_button'),
          );
          await tester.ensureVisible(closeEditFinder);
          await tester.pumpAndSettle();
          await tester.tap(closeEditFinder);
          await tester.pumpAndSettle();
          expectInvertedForDarkMode(
            tester.widget<ButtonStyleButton>(editAlarmFinder),
          );

          // 3. Open Settings -> Max Alert Time Limit -> Set Time Limit (Number Pad)
          final settingsBtnFinder = find.byKey(
            const Key('menu_bar_settings_button'),
          );
          await tester.ensureVisible(settingsBtnFinder);
          await tester.tap(settingsBtnFinder);
          await tester.pumpAndSettle();

          final settingsScrollable = find.descendant(
            of: find.byKey(const Key('rousegrid_unified_settings_screen')),
            matching: find.byType(Scrollable),
          );
          final maxLimitSectionBtn = find.byKey(
            const Key('settings_section_button_max_alert_time_limit'),
          );
          await tester.scrollUntilVisible(
            maxLimitSectionBtn,
            150,
            scrollable: settingsScrollable,
          );
          await tester.ensureVisible(maxLimitSectionBtn);
          await tester.pumpAndSettle();
          await tester.tap(maxLimitSectionBtn);
          await tester.pumpAndSettle();

          final openNumPadFinder = find.byKey(
            const Key('open_number_pad_button'),
          );
          await tester.ensureVisible(openNumPadFinder);
          await tester.pumpAndSettle();
          await tester.tap(openNumPadFinder);
          await tester.pumpAndSettle();

          // Tap digit '5' in Dark Mode -> white background + black text
          final digit5Finder = find.byKey(const Key('numpad_key_5'));
          await tester.tap(digit5Finder);
          await tester.pumpAndSettle();
          expectInvertedForDarkMode(
            tester.widget<ButtonStyleButton>(digit5Finder),
          );

          // Switch to Light Mode while dialog is open -> black background + white text
          await ctrl.setThemeModeName('light');
          await tester.pumpAndSettle();
          expectInvertedForLightMode(
            tester.widget<ButtonStyleButton>(digit5Finder),
          );

          await tester.tap(find.byKey(const Key('numpad_cancel_button')));
          await tester.pumpAndSettle();
          expectInvertedForLightMode(
            tester.widget<ButtonStyleButton>(openNumPadFinder),
          );

          ctrl.dispose();
        },
      );
    },
  );
}
