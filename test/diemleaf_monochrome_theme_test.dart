import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/theme/rousegrid_monochrome_theme.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Diemleaf Monochrome Colour Schema & Dynamic Button Outlines', () {
    test('Light and Dark ColorSchemes match Diemleaf pure Black & White tokens', () {
      final light = RousegridMonochromeTheme.light();
      final dark = RousegridMonochromeTheme.dark();

      expect(light.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
      expect(light.colorScheme.surface, const Color(0xFFFFFFFF));
      expect(light.colorScheme.onSurface, const Color(0xFF000000));
      expect(light.colorScheme.primary, const Color(0xFF000000));
      expect(light.colorScheme.onPrimary, const Color(0xFFFFFFFF));
      expect(light.colorScheme.outline, const Color(0xFF000000));
      expect(light.colorScheme.outlineVariant, const Color(0xFF000000));
      expect(light.colorScheme.surfaceTint, Colors.transparent);
      expect(light.colorScheme.error, const Color(0xFFD70015));

      expect(dark.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(dark.colorScheme.surface, const Color(0xFF000000));
      expect(dark.colorScheme.onSurface, const Color(0xFFFFFFFF));
      expect(dark.colorScheme.primary, const Color(0xFFFFFFFF));
      expect(dark.colorScheme.onPrimary, const Color(0xFF000000));
      expect(dark.colorScheme.outline, const Color(0xFFFFFFFF));
      expect(dark.colorScheme.outlineVariant, const Color(0xFFFFFFFF));
      expect(dark.colorScheme.surfaceTint, Colors.transparent);
      expect(dark.colorScheme.error, const Color(0xFFFF453A));
    });

    test('Dynamic button container, foreground, and outline invert on press/select', () {
      const idle = <WidgetState>{};
      const pressed = <WidgetState>{WidgetState.pressed};
      const selected = <WidgetState>{WidgetState.selected};

      // Light mode: idle = White bg + Black text + 1.0px Black outline
      expect(
        RousegridMonochromeTheme.resolveDynamicButtonContainer(
          isLight: true,
          states: idle,
        ),
        const Color(0xFFFFFFFF),
      );
      expect(
        RousegridMonochromeTheme.resolveDynamicButtonForeground(
          isLight: true,
          states: idle,
        ),
        const Color(0xFF000000),
      );
      expect(
        RousegridMonochromeTheme.resolveDynamicButtonSide(
          isLight: true,
          states: idle,
        ),
        const BorderSide(color: Color(0xFF000000), width: 1.0),
      );

      // Light mode pressed/selected: Black bg + White text + 1.5px White outline
      for (final activeState in [pressed, selected]) {
        expect(
          RousegridMonochromeTheme.resolveDynamicButtonContainer(
            isLight: true,
            states: activeState,
          ),
          const Color(0xFF000000),
        );
        expect(
          RousegridMonochromeTheme.resolveDynamicButtonForeground(
            isLight: true,
            states: activeState,
          ),
          const Color(0xFFFFFFFF),
        );
        expect(
          RousegridMonochromeTheme.resolveDynamicButtonSide(
            isLight: true,
            states: activeState,
          ),
          const BorderSide(color: Color(0xFFFFFFFF), width: 1.5),
        );
      }

      // Dark mode: idle = Black bg + White text + 1.0px White outline
      expect(
        RousegridMonochromeTheme.resolveDynamicButtonContainer(
          isLight: false,
          states: idle,
        ),
        const Color(0xFF000000),
      );
      expect(
        RousegridMonochromeTheme.resolveDynamicButtonForeground(
          isLight: false,
          states: idle,
        ),
        const Color(0xFFFFFFFF),
      );
      expect(
        RousegridMonochromeTheme.resolveDynamicButtonSide(
          isLight: false,
          states: idle,
        ),
        const BorderSide(color: Color(0xFFFFFFFF), width: 1.0),
      );

      // Dark mode pressed/selected: White bg + Black text + 1.5px Black outline
      for (final activeState in [pressed, selected]) {
        expect(
          RousegridMonochromeTheme.resolveDynamicButtonContainer(
            isLight: false,
            states: activeState,
          ),
          const Color(0xFFFFFFFF),
        );
        expect(
          RousegridMonochromeTheme.resolveDynamicButtonForeground(
            isLight: false,
            states: activeState,
          ),
          const Color(0xFF000000),
        );
        expect(
          RousegridMonochromeTheme.resolveDynamicButtonSide(
            isLight: false,
            states: activeState,
          ),
          const BorderSide(color: Color(0xFF000000), width: 1.5),
        );
      }
    });

    testWidgets(
      'RousegridApp dynamically switches button and card outlines between Light and Dark modes',
      (tester) async {
        final fakeBridge = FakeVoicePlatformBridge();
        final controller = PresetMessageController(bridge: fakeBridge);
        await controller.initialize();
        await controller.setThemeModeName('light');

        await tester.pumpWidget(RousegridApp(controller: controller));
        await tester.pumpAndSettle();

        // Verify idle Wake-Up Alarm Audio Loop card is removed and Light Mode theme & dynamic button outline apply.
        expect(find.byKey(const Key('idle_alarm_sequencer_card')), findsNothing);
        final lightButtonCtx = tester.element(
          find.byKey(const Key('pick_wake_up_time_button')),
        );
        final lightTheme = Theme.of(lightButtonCtx);
        expect(lightTheme.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
        final lightBtnStyle = lightTheme.filledButtonTheme.style!;
        expect(
          lightBtnStyle.side!.resolve(const <WidgetState>{}),
          const BorderSide(color: Color(0xFF000000), width: 1.0),
        );
        expect(
          lightBtnStyle.side!.resolve(const <WidgetState>{WidgetState.pressed}),
          const BorderSide(color: Color(0xFFFFFFFF), width: 1.5),
        );

        // Open Edit Alarm and verify selected vs unselected Alerts row inversion in Light Mode.
        final editAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
        await tester.ensureVisible(editAlarmBtn);
        await tester.pumpAndSettle();
        await tester.tap(editAlarmBtn);
        await tester.pumpAndSettle();

        Container alertContainer(String keySuffix) {
          final tileFinder = find.byKey(Key('calendar_event_alert_$keySuffix'));
          return tester.widget<Container>(
            find.descendant(of: tileFinder, matching: find.byType(Container)),
          );
        }

        final selectedLightBox =
            alertContainer('no_alert').decoration! as BoxDecoration;
        expect(selectedLightBox.color, const Color(0xFF000000));
        expect(
          (selectedLightBox.border! as Border).top,
          const BorderSide(color: Color(0xFFFFFFFF), width: 1.5),
        );

        final unselectedLightBox =
            alertContainer('notify_with_alarm_and_vibration').decoration!
                as BoxDecoration;
        expect(unselectedLightBox.color, const Color(0xFFFFFFFF));
        expect(
          (unselectedLightBox.border! as Border).top,
          const BorderSide(color: Color(0xFF000000), width: 1.0),
        );

        // Switch to Dark Mode and verify dynamic inversion of outlines & fills.
        await controller.setThemeModeName('dark');
        await tester.pumpAndSettle();

        final darkCtx = tester.element(
          find.byKey(const Key('calendar_event_save_button')),
        );
        final darkTheme = Theme.of(darkCtx);
        expect(darkTheme.scaffoldBackgroundColor, const Color(0xFF000000));
        final darkBtnStyle = darkTheme.filledButtonTheme.style!;
        expect(
          darkBtnStyle.side!.resolve(const <WidgetState>{}),
          const BorderSide(color: Color(0xFFFFFFFF), width: 1.0),
        );
        expect(
          darkBtnStyle.side!.resolve(const <WidgetState>{WidgetState.pressed}),
          const BorderSide(color: Color(0xFF000000), width: 1.5),
        );

        final selectedDarkBox =
            alertContainer('no_alert').decoration! as BoxDecoration;
        expect(selectedDarkBox.color, const Color(0xFFFFFFFF));
        expect(
          (selectedDarkBox.border! as Border).top,
          const BorderSide(color: Color(0xFF000000), width: 1.5),
        );

        final unselectedDarkBox =
            alertContainer('notify_with_alarm_and_vibration').decoration!
                as BoxDecoration;
        expect(unselectedDarkBox.color, const Color(0xFF000000));
        expect(
          (unselectedDarkBox.border! as Border).top,
          const BorderSide(color: Color(0xFFFFFFFF), width: 1.0),
        );
      },
    );
  });
}
