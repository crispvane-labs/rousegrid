import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/theme/rousegrid_monochrome_theme.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Edit Alarm — Not Pinned / Pinned Dynamic Monochrome Toggle Button (Zero Star Icons)',
    () {
      void expectButtonColors(
        ButtonStyleButton button, {
        required Color background,
        required Color outline,
        required Color text,
      }) {
        expect(
          button.style!.backgroundColor!.resolve(const <WidgetState>{}),
          background,
        );
        expect(
          button.style!.side!.resolve(const <WidgetState>{})?.color,
          outline,
        );
        expect(
          button.style!.foregroundColor!.resolve(const <WidgetState>{}),
          text,
        );
      }

      testWidgets(
        'renders Not Pinned vs Pinned titles without star icon and dynamically updates background, outline, and text colors across Light and Dark modes',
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

          final editAlarmFinder = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmFinder);
          await tester.tap(editAlarmFinder);
          await tester.pumpAndSettle();

          final pinBtnFinder = find.byKey(
            const Key('calendar_event_pinned_button'),
          );
          expect(pinBtnFinder, findsOneWidget);

          // 1. Light Mode — Not Pinned state:
          //    White background (#FFFFFF), Black outline (#000000), Black text (#000000), label 'Not Pinned', zero star icons.
          expect(
            find.descendant(
              of: pinBtnFinder,
              matching: find.text('Not Pinned'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(of: pinBtnFinder, matching: find.text('Pinned')),
            findsNothing,
          );
          expect(find.byIcon(Icons.star), findsNothing);
          expectButtonColors(
            tester.widget<ButtonStyleButton>(pinBtnFinder),
            background: RousegridMonochromeTheme.pureWhite,
            outline: RousegridMonochromeTheme.pureBlack,
            text: RousegridMonochromeTheme.pureBlack,
          );

          // 2. Tap button -> Light Mode — Pinned state:
          //    Black background (#000000), White outline (#FFFFFF), White text (#FFFFFF), label 'Pinned', zero star icons.
          await tester.tap(pinBtnFinder);
          await tester.pumpAndSettle();

          expect(
            find.descendant(of: pinBtnFinder, matching: find.text('Pinned')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: pinBtnFinder,
              matching: find.text('Not Pinned'),
            ),
            findsNothing,
          );
          expect(find.byIcon(Icons.star), findsNothing);
          expectButtonColors(
            tester.widget<ButtonStyleButton>(pinBtnFinder),
            background: RousegridMonochromeTheme.pureBlack,
            outline: RousegridMonochromeTheme.pureWhite,
            text: RousegridMonochromeTheme.pureWhite,
          );

          // 3. Dynamically switch to Dark / Black Mode while Pinned:
          //    White background (#FFFFFF), Black outline (#000000), Black text (#000000), label 'Pinned'.
          await ctrl.setThemeModeName('dark');
          await tester.pumpAndSettle();

          expect(
            find.descendant(of: pinBtnFinder, matching: find.text('Pinned')),
            findsOneWidget,
          );
          expectButtonColors(
            tester.widget<ButtonStyleButton>(pinBtnFinder),
            background: RousegridMonochromeTheme.pureWhite,
            outline: RousegridMonochromeTheme.pureBlack,
            text: RousegridMonochromeTheme.pureBlack,
          );

          // 4. Tap button in Dark / Black Mode -> toggles back to Not Pinned:
          //    Black background (#000000), White outline (#FFFFFF), White text (#FFFFFF), label 'Not Pinned'.
          await tester.tap(pinBtnFinder);
          await tester.pumpAndSettle();

          expect(
            find.descendant(
              of: pinBtnFinder,
              matching: find.text('Not Pinned'),
            ),
            findsOneWidget,
          );
          expectButtonColors(
            tester.widget<ButtonStyleButton>(pinBtnFinder),
            background: RousegridMonochromeTheme.pureBlack,
            outline: RousegridMonochromeTheme.pureWhite,
            text: RousegridMonochromeTheme.pureWhite,
          );

          // 5. Switch back to Light Mode -> Not Pinned dynamically renders White bg + Black outline + Black text;
          //    then tap to Pinned and Save -> persists Pinned without any star icon on Homescreen.
          await ctrl.setThemeModeName('light');
          await tester.pumpAndSettle();
          expectButtonColors(
            tester.widget<ButtonStyleButton>(pinBtnFinder),
            background: RousegridMonochromeTheme.pureWhite,
            outline: RousegridMonochromeTheme.pureBlack,
            text: RousegridMonochromeTheme.pureBlack,
          );

          await tester.tap(pinBtnFinder);
          await tester.pumpAndSettle();

          final saveBtn = find.byKey(const Key('calendar_event_save_button'));
          await tester.ensureVisible(saveBtn);
          await tester.pumpAndSettle();
          await tester.tap(saveBtn);
          await tester.pumpAndSettle();

          expect(ctrl.dailySchedule.isPinned, isTrue);
          expect(
            find.byKey(const Key('scheduled_event_pinned_badge')),
            findsOneWidget,
          );
          expect(find.byIcon(Icons.star), findsNothing);

          ctrl.dispose();
        },
      );
    },
  );
}
