import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/theme/rousegrid_monochrome_theme.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Item 9 of 10 — Markdown Notes Folder & Live Sync Dynamic Monochrome Sync Now Button',
    () {
      testWidgets(
        'tapping Sync Now turns button into black background + white outline + white text in Light Mode, dynamically updates to white background + black outline + black text in Dark Mode, and mirrors identically in Settings',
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

          final homescreenSyncBtn = find.byKey(
            const Key('markdown_sync_now_button'),
          );
          await tester.ensureVisible(homescreenSyncBtn);
          await tester.pumpAndSettle();

          // 1. Idle state before user taps Sync Now in Light Mode:
          //    White background (#FFFFFF), Black outline (#000000), Black text (#000000).
          expect(ctrl.isMarkdownSyncNowTapped, isFalse);
          final ButtonStyleButton idleLightBtn =
              tester.widget<ButtonStyleButton>(homescreenSyncBtn);
          expect(
            idleLightBtn.style!.backgroundColor!.resolve(const <WidgetState>{}),
            RousegridMonochromeTheme.pureWhite,
          );
          expect(
            idleLightBtn.style!.foregroundColor!.resolve(const <WidgetState>{}),
            RousegridMonochromeTheme.pureBlack,
          );
          expect(
            idleLightBtn.style!.side!.resolve(const <WidgetState>{})?.color,
            RousegridMonochromeTheme.pureBlack,
          );

          // 2. User taps Sync Now in Light Mode -> turns into Black background (#000000),
          //    White button outline (#FFFFFF), and White text/icon (#FFFFFF).
          await tester.tap(homescreenSyncBtn);
          await tester.pumpAndSettle();

          expect(ctrl.isMarkdownSyncNowTapped, isTrue);
          // Batch 6 Item 6/17: Never show 'Markdown file (...md) is up to date in ...' info box.
          expect(find.textContaining('is up to date in'), findsNothing);
          expect(ctrl.statusBanner, isNull);
          expect(find.byKey(const Key('status_banner_container')), findsNothing);
          final ButtonStyleButton tappedLightBtn =
              tester.widget<ButtonStyleButton>(homescreenSyncBtn);
          expect(
            tappedLightBtn.style!.backgroundColor!.resolve(
              const <WidgetState>{},
            ),
            RousegridMonochromeTheme.pureBlack,
          );
          expect(
            tappedLightBtn.style!.foregroundColor!.resolve(
              const <WidgetState>{},
            ),
            RousegridMonochromeTheme.pureWhite,
          );
          expect(
            tappedLightBtn.style!.iconColor!.resolve(const <WidgetState>{}),
            RousegridMonochromeTheme.pureWhite,
          );
          final BorderSide? lightSide = tappedLightBtn.style!.side!.resolve(
            const <WidgetState>{},
          );
          expect(lightSide?.color, RousegridMonochromeTheme.pureWhite);
          expect(lightSide?.width, 1.5);

          // 3. Switch dynamically to Dark Mode -> button dynamically updates to
          //    White background (#FFFFFF), Black button outline (#000000), and Black text/icon (#000000).
          await ctrl.setThemeModeName('dark');
          await tester.pumpAndSettle();

          final ButtonStyleButton tappedDarkBtn =
              tester.widget<ButtonStyleButton>(homescreenSyncBtn);
          expect(
            tappedDarkBtn.style!.backgroundColor!.resolve(
              const <WidgetState>{},
            ),
            RousegridMonochromeTheme.pureWhite,
          );
          expect(
            tappedDarkBtn.style!.foregroundColor!.resolve(
              const <WidgetState>{},
            ),
            RousegridMonochromeTheme.pureBlack,
          );
          expect(
            tappedDarkBtn.style!.iconColor!.resolve(const <WidgetState>{}),
            RousegridMonochromeTheme.pureBlack,
          );
          final BorderSide? darkSide = tappedDarkBtn.style!.side!.resolve(
            const <WidgetState>{},
          );
          expect(darkSide?.color, RousegridMonochromeTheme.pureBlack);
          expect(darkSide?.width, 1.5);

          // 4. Open Settings -> Markdown Notes Folder & Live Sync -> confirm Settings Sync Now button
          //    also reflects the exact Dark Mode active monochrome styling and dynamically flips back in Light Mode.
          final settingsMenuBtn = find.byKey(
            const Key('menu_bar_settings_button'),
          );
          await tester.ensureVisible(settingsMenuBtn);
          await tester.tap(settingsMenuBtn);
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
          await tester.pumpAndSettle();
          await tester.tap(mdSectionBtn);
          await tester.pumpAndSettle();

          final settingsSyncBtn = find.byKey(
            const Key('settings_markdown_sync_now_button'),
          );
          await tester.ensureVisible(settingsSyncBtn);
          await tester.pumpAndSettle();

          final ButtonStyleButton settingsDarkBtn =
              tester.widget<ButtonStyleButton>(settingsSyncBtn);
          expect(
            settingsDarkBtn.style!.backgroundColor!.resolve(
              const <WidgetState>{},
            ),
            RousegridMonochromeTheme.pureWhite,
          );
          expect(
            settingsDarkBtn.style!.foregroundColor!.resolve(
              const <WidgetState>{},
            ),
            RousegridMonochromeTheme.pureBlack,
          );
          expect(
            settingsDarkBtn.style!.side!.resolve(const <WidgetState>{})?.color,
            RousegridMonochromeTheme.pureBlack,
          );

          await ctrl.setThemeModeName('light');
          await tester.pumpAndSettle();

          final ButtonStyleButton settingsLightBtn =
              tester.widget<ButtonStyleButton>(settingsSyncBtn);
          expect(
            settingsLightBtn.style!.backgroundColor!.resolve(
              const <WidgetState>{},
            ),
            RousegridMonochromeTheme.pureBlack,
          );
          expect(
            settingsLightBtn.style!.foregroundColor!.resolve(
              const <WidgetState>{},
            ),
            RousegridMonochromeTheme.pureWhite,
          );
          expect(
            settingsLightBtn.style!.side!.resolve(const <WidgetState>{})?.color,
            RousegridMonochromeTheme.pureWhite,
          );

          ctrl.dispose();
        },
      );
    },
  );
}
