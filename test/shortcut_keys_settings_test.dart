import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/help/help_topics_repository.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/shortcuts/shortcut_keys_model.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Shortcut Keys Feature 1 of 2 — Vanilla Unassigned Default, Persistence, Settings Customization & Live Dispatch',
    () {
      test(
        'vanilla installation assigns zero shortcut keys to any element and lists all actions strictly A-Z',
        () async {
          final bridge = FakeVoicePlatformBridge();
          final ctrl = PresetMessageController(bridge: bridge);
          await ctrl.initialize();

          expect(ctrl.shortcutBindings.isEmpty, isTrue);
          expect(ctrl.shortcutBindings.assignedCount, 0);
          for (final action in RousegridShortcutAction.values) {
            expect(ctrl.shortcutBindings.bindingFor(action), isNull);
            expect(ctrl.shortcutBindings.displayLabelFor(action), 'Unassigned');
          }

          final alpha = RousegridShortcutAction.alphabetical;
          final labels = alpha.map((a) => a.label).toList();
          final sortedCheck = List<String>.from(labels)
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
          expect(labels, equals(sortedCheck));

          // Assign a binding, verify persistence across re-init, conflict reassignment, clear, and reset.
          final ctrlK = ShortcutKeyBinding(
            keyId: LogicalKeyboardKey.keyK.keyId,
            keyLabel: 'K',
            control: true,
          );
          final firstConflict = await ctrl.setShortcutBinding(
            RousegridShortcutAction.openSettings,
            ctrlK,
          );
          expect(firstConflict, isNull);
          expect(ctrl.shortcutBindings.assignedCount, 1);
          expect(
            ctrl.shortcutBindings.displayLabelFor(
              RousegridShortcutAction.openSettings,
            ),
            'Ctrl+K',
          );

          // Reload a fresh controller from the same storage bridge -> binding persists.
          final reloaded = PresetMessageController(bridge: bridge);
          await reloaded.initialize();
          expect(
            reloaded.shortcutBindings.displayLabelFor(
              RousegridShortcutAction.openSettings,
            ),
            'Ctrl+K',
          );

          // Reassigning Ctrl+K to another action cleanly resolves the conflict.
          final conflict = await reloaded.setShortcutBinding(
            RousegridShortcutAction.toggleLightDarkMode,
            ctrlK,
          );
          expect(conflict, RousegridShortcutAction.openSettings);
          expect(
            reloaded.shortcutBindings.bindingFor(
              RousegridShortcutAction.openSettings,
            ),
            isNull,
          );
          expect(
            reloaded.shortcutBindings.displayLabelFor(
              RousegridShortcutAction.toggleLightDarkMode,
            ),
            'Ctrl+K',
          );

          await reloaded.resetAllShortcutBindings();
          expect(reloaded.shortcutBindings.isEmpty, isTrue);
          expect(reloaded.shortcutBindings.assignedCount, 0);

          ctrl.dispose();
          reloaded.dispose();
        },
      );

      testWidgets(
        'Settings -> Shortcut Keys lists all elements alphabetically as Unassigned on first startup, captures and saves custom keybindings, and executes them live on homescreen',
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

          // Open Settings -> Shortcut Keys.
          await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
          await tester.pumpAndSettle();

          final settingsScrollable = find.descendant(
            of: find.byKey(const Key('rousegrid_unified_settings_screen')),
            matching: find.byType(Scrollable),
          );
          final shortcutSectionBtn = find.byKey(
            const Key('settings_section_button_shortcut_keys'),
          );
          await tester.scrollUntilVisible(
            shortcutSectionBtn,
            150,
            scrollable: settingsScrollable,
          );
          await tester.ensureVisible(shortcutSectionBtn);
          await tester.tap(shortcutSectionBtn);
          await tester.pumpAndSettle();

          // Vanilla state: 0 / N assigned.
          expect(
            find.text('0 / ${RousegridShortcutAction.values.length} assigned'),
            findsOneWidget,
          );

          // Assign Ctrl+D to 'Settings: Toggle Light / Dark Mode'.
          final assignToggleThemeBtn = find.byKey(
            Key(
              'shortcut_assign_button_${RousegridShortcutAction.toggleLightDarkMode.id}',
            ),
          );
          await tester.ensureVisible(assignToggleThemeBtn);
          await tester.pumpAndSettle();
          await tester.tap(assignToggleThemeBtn);
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('shortcut_key_capture_dialog')),
            findsOneWidget,
          );

          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
          await tester.pumpAndSettle();
          await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();

          expect(find.text('Ctrl+D'), findsOneWidget);

          await tester.tap(
            find.byKey(const Key('shortcut_capture_save_button')),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('1 / ${RousegridShortcutAction.values.length} assigned'),
            findsOneWidget,
          );
          expect(
            ctrl.shortcutBindings.displayLabelFor(
              RousegridShortcutAction.toggleLightDarkMode,
            ),
            'Ctrl+D',
          );

          // Close Settings back to homescreen and press Ctrl+D -> toggles Light -> Dark mode live!
          await tester.tap(
            find.byKey(const Key('close_settings_screen_button')),
          );
          await tester.pumpAndSettle();

          expect(ctrl.themeModeName, 'light');
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
          await tester.pumpAndSettle();
          await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();

          expect(ctrl.themeModeName, 'dark');

          ctrl.dispose();
        },
      );

      testWidgets(
        'Help menu (HelpTopicsRepository & Settings -> How To) includes alphabetical Shortcut Keys guide reflecting vanilla Unassigned default and live custom bindings',
        (WidgetTester tester) async {
          // 1. HelpTopicsRepository includes 'Shortcut Keys' strictly alphabetically across desktop & mobile.
          final desktopTopics = HelpTopicsRepository.entriesForPlatform(
            TargetPlatform.macOS,
          );
          final desktopTitles = desktopTopics.map((t) => t.title).toList();
          expect(desktopTitles, contains('Shortcut Keys'));
          final sortedDesktop = List<String>.from(desktopTitles)
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
          expect(desktopTitles, equals(sortedDesktop));

          final shortcutTopicVanilla = desktopTopics.firstWhere(
            (t) => t.id == 'shortcut_keys',
          );
          for (final action in RousegridShortcutAction.alphabetical) {
            expect(
              shortcutTopicVanilla.body,
              contains('• ${action.label} — Unassigned'),
            );
          }

          // 2. Settings -> How To -> Shortcut Keys renders live bindings alphabetically.
          tester.view.physicalSize = const Size(1344, 2992);
          tester.view.devicePixelRatio = 2.625;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final bridge = FakeVoicePlatformBridge();
          final ctrl = PresetMessageController(bridge: bridge);
          await ctrl.initialize();
          await ctrl.setShortcutBinding(
            RousegridShortcutAction.openSettings,
            ShortcutKeyBinding(
              keyId: LogicalKeyboardKey.keyS.keyId,
              keyLabel: 'S',
              control: true,
              shift: true,
            ),
          );

          await tester.pumpWidget(RousegridApp(controller: ctrl));
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
          await tester.pumpAndSettle();

          final howToBtn = find.byKey(
            const Key('settings_section_button_how_to'),
          );
          await tester.ensureVisible(howToBtn);
          await tester.tap(howToBtn);
          await tester.pumpAndSettle();

          final guideBtn = find.byKey(
            const Key('howto_guide_button_shortcut_keys_guide'),
          );
          await tester.ensureVisible(guideBtn);
          await tester.tap(guideBtn);
          await tester.pumpAndSettle();

          final guideBody = find.byKey(
            const Key('howto_guide_body_shortcut_keys_guide'),
          );
          expect(guideBody, findsOneWidget);
          expect(
            find.descendant(
              of: guideBody,
              matching: find.textContaining(
                '• Homescreen: Open Settings — Ctrl+Shift+S',
              ),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: guideBody,
              matching: find.textContaining(
                '• Archived Preset Reminders: Add New Reminder — Unassigned',
              ),
            ),
            findsOneWidget,
          );

          ctrl.dispose();
        },
      );
    },
  );
}
