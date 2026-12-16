import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/theme/rousegrid_monochrome_theme.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Batch 6 Item 11 of 17 — Edit Alarm Start Date & Time Mutual Exclusivity',
    () {
      void expectActive(ButtonStyleButton btn, {required bool isLight}) {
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
        'selecting Start Date switches Start Time back to default inactive monochrome scheme and vice versa in Light and Dark modes',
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

          final dateBtn = find.byKey(
            const Key('calendar_event_start_date_button'),
          );
          final timeBtn = find.byKey(
            const Key('calendar_event_start_time_button'),
          );

          // Initially both Start Date and Start Time are inactive in Light Mode.
          expectInactive(tester.widget<ButtonStyleButton>(dateBtn), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(timeBtn), isLight: true);

          // 1. Tap Date -> Date becomes active (black bg, white text); Time stays inactive.
          await tester.tap(dateBtn);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();

          expectActive(tester.widget<ButtonStyleButton>(dateBtn), isLight: true);
          expectInactive(tester.widget<ButtonStyleButton>(timeBtn), isLight: true);

          // 2. Tap Time -> Time becomes active; Date switches back to default inactive scheme!
          await tester.tap(timeBtn);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();

          expectInactive(tester.widget<ButtonStyleButton>(dateBtn), isLight: true);
          expectActive(tester.widget<ButtonStyleButton>(timeBtn), isLight: true);

          // 3. Switch to Dark Mode -> Time remains active (white bg, black text), Date remains inactive (black bg, white text).
          await ctrl.setThemeModeName('dark');
          await tester.pumpAndSettle();

          expectInactive(tester.widget<ButtonStyleButton>(dateBtn), isLight: false);
          expectActive(tester.widget<ButtonStyleButton>(timeBtn), isLight: false);

          // 4. Tap Date in Dark Mode -> Date becomes active (white bg, black text), Time reverts to inactive (black bg, white text).
          await tester.tap(dateBtn);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();

          expectActive(tester.widget<ButtonStyleButton>(dateBtn), isLight: false);
          expectInactive(tester.widget<ButtonStyleButton>(timeBtn), isLight: false);

          ctrl.dispose();
        },
      );
    },
  );
}
