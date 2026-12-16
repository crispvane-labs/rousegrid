import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/calendar_alarm/diemleaf_date_time_dialogs.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/theme/rousegrid_monochrome_theme.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Set Time Box — Number-Pad-Only Input & Monochrome Hour Highlight (Zero 1–12 / 00–55 Buttons)',
    () {
      TextSpan? findHighlightedChildSpan(TextSpan root) {
        final children = root.children;
        if (children == null) return null;
        for (final span in children) {
          if (span is TextSpan && span.style?.backgroundColor != null) {
            return span;
          }
        }
        return null;
      }

      testWidgets(
        'eliminates 1–12 hour and 00–55 minute buttons across Start Time and End Time, highlights only Hour numbers with black background + white text in Light Mode (and white background + black text in Dark Mode), and types Hour & Minutes via monochrome number pad',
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

          // Open Edit Alarm -> tap Start Time box.
          final editBtn = find.byKey(const Key('pick_wake_up_time_button'));
          await tester.ensureVisible(editBtn);
          await tester.tap(editBtn);
          await tester.pumpAndSettle();

          await tester.tap(
            find.byKey(const Key('calendar_event_start_time_button')),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('diemleaf_set_time_dialog')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('diemleaf_set_time_number_pad')),
            findsOneWidget,
          );

          // 1. Confirm ALL '1-12' hour buttons, '00-55' minute buttons, and mode-toggle button are eliminated.
          for (final h in const <int>[12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]) {
            expect(
              find.byKey(Key('diemleaf_clock_hour_option_$h')),
              findsNothing,
            );
          }
          for (int m = 0; m < 60; m += 5) {
            expect(
              find.byKey(Key('diemleaf_clock_min_option_$m')),
              findsNothing,
            );
          }
          expect(
            find.byKey(const Key('diemleaf_set_time_toggle_mode_button')),
            findsNothing,
          );

          // 2. Confirm ONLY the numbers in the 'Hour' textbox are highlighted (black background, white text in Light Mode),
          //    while the 'Minutes' textbox numbers are NOT highlighted on open.
          final hourFieldFinder = find.byKey(
            const Key('diemleaf_set_time_hour_textfield'),
          );
          final minFieldFinder = find.byKey(
            const Key('diemleaf_set_time_minute_textfield'),
          );
          final hourField = tester.widget<TextField>(hourFieldFinder);
          final minField = tester.widget<TextField>(minFieldFinder);
          final hourCtrl =
              hourField.controller! as MonochromeHighlightTextEditingController;
          final minCtrl =
              minField.controller! as MonochromeHighlightTextEditingController;

          expect(hourCtrl.isFieldActive, isTrue);
          expect(hourCtrl.selection.baseOffset, 0);
          expect(hourCtrl.selection.extentOffset, hourCtrl.text.length);

          expect(minCtrl.isFieldActive, isFalse);
          expect(minCtrl.selection.isCollapsed, isTrue);

          final hourCtx = tester.element(hourFieldFinder);
          final lightHourSpan = hourCtrl.buildTextSpan(
            context: hourCtx,
            style: const TextStyle(),
            withComposing: false,
          );
          final lightHighlightedHour = findHighlightedChildSpan(lightHourSpan);
          expect(lightHighlightedHour, isNotNull);
          expect(
            lightHighlightedHour!.style!.backgroundColor,
            RousegridMonochromeTheme.pureBlack,
          );
          expect(
            lightHighlightedHour.style!.color,
            RousegridMonochromeTheme.pureWhite,
          );

          final minCtx = tester.element(minFieldFinder);
          final lightMinSpan = minCtrl.buildTextSpan(
            context: minCtx,
            style: const TextStyle(),
            withComposing: false,
          );
          expect(findHighlightedChildSpan(lightMinSpan), isNull);

          // 3. Dynamically switch to Dark Mode -> Hour highlight flips to white background + black text.
          await ctrl.setThemeModeName('dark');
          await tester.pumpAndSettle();

          final darkHourSpan = hourCtrl.buildTextSpan(
            context: tester.element(hourFieldFinder),
            style: const TextStyle(),
            withComposing: false,
          );
          final darkHighlightedHour = findHighlightedChildSpan(darkHourSpan);
          expect(darkHighlightedHour, isNotNull);
          expect(
            darkHighlightedHour!.style!.backgroundColor,
            RousegridMonochromeTheme.pureWhite,
          );
          expect(
            darkHighlightedHour.style!.color,
            RousegridMonochromeTheme.pureBlack,
          );

          await ctrl.setThemeModeName('light');
          await tester.pumpAndSettle();

          // 4. Type '8' on the number pad -> replaces highlighted Hour digits; tap Minutes -> highlights Minutes and types '45'.
          await tester.tap(find.byKey(const Key('set_time_numpad_key_8')));
          await tester.pumpAndSettle();
          expect(hourCtrl.text, '8');
          expect(hourCtrl.selection.isCollapsed, isTrue);

          await tester.tap(minFieldFinder);
          await tester.pumpAndSettle();
          expect(minCtrl.isFieldActive, isTrue);
          expect(hourCtrl.isFieldActive, isFalse);
          expect(minCtrl.selection.baseOffset, 0);
          expect(minCtrl.selection.extentOffset, minCtrl.text.length);

          await tester.tap(find.byKey(const Key('set_time_numpad_key_4')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('set_time_numpad_key_5')));
          await tester.pumpAndSettle();
          expect(minCtrl.text, '45');

          await tester.tap(find.byKey(const Key('diemleaf_set_time_ok_button')));
          await tester.pumpAndSettle();

          expect(find.text('08:45 (8:45 AM)'), findsOneWidget);

          // 5. Verify End Time box also opens the exact same number-pad-only dialog with zero 1–12 / 00–55 buttons.
          await tester.tap(
            find.byKey(const Key('calendar_event_end_time_button')),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('diemleaf_set_time_number_pad')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('diemleaf_clock_hour_option_12')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('diemleaf_clock_min_option_0')),
            findsNothing,
          );

          await tester.tap(
            find.byKey(const Key('diemleaf_set_time_cancel_button')),
          );
          await tester.pumpAndSettle();

          ctrl.dispose();
        },
      );
    },
  );
}
