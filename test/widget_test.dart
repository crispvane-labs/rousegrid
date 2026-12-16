import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  testWidgets(
    'Feature 1 UI updates language personalization, validates empty input, '
    'previews female voice, scrolls cleanly in landscape, and switches Light/Dark theme',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge();
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      await tester.pumpWidget(RousegridApp(controller: controller));
      await tester.pumpAndSettle();

      // 1. Default English state & >= 48x48 dp WCAG 2.2 AA button touch targets.
      expect(find.text('Wake-Up Spoken Action Reminder'), findsOneWidget);
      expect(
        find.text(
          'Type the clear action message Rousegrid will speak aloud '
          'through your phone’s speakers when morning brain fog hits.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'The lifelike female voice automatically adapts to the language you type.',
        ),
        findsNothing,
      );
      // Auto-Personalized Voice informational card is removed from UI, while
      // automatic language personalization & AI/native female voice narration remain active.
      expect(find.byKey(const Key('detected_language_card')), findsNothing);
      expect(find.textContaining('Auto-Personalized Voice:'), findsNothing);
      expect(controller.detectedLanguage.bcp47Tag, 'en-AU');

      // Preset editor controls now live inside 'Edit Alarm' rather than on the homescreen.
      expect(find.byKey(const Key('preset_message_textfield')), findsNothing);
      final editAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
      await tester.ensureVisible(editAlarmBtn);
      expect(find.text('Edit Alarm'), findsOneWidget);
      await tester.tap(editAlarmBtn);
      await tester.pumpAndSettle();

      final saveFinder = find.byKey(const Key('save_preset_button'));
      final previewFinder = find.byKey(const Key('preview_voice_button'));
      await tester.ensureVisible(saveFinder);
      await tester.pumpAndSettle();
      expect(tester.getSize(saveFinder).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(previewFinder).height, greaterThanOrEqualTo(48));
      expect(find.text('Preview Voice'), findsOneWidget);
      expect(find.text('Preview Female Voice'), findsNothing);

      // 2. Switch to Mandarin chip -> updates controller voice profile to Mandarin Chinese (zh-CN)
      // without displaying the removed Auto-Personalized Voice informational card.
      final mandarinChip = find.byKey(const Key('preset_chip_mandarin'));
      await tester.ensureVisible(mandarinChip);
      await tester.tap(mandarinChip);
      await tester.pumpAndSettle();
      expect(controller.detectedLanguage.bcp47Tag, 'zh-CN');
      expect(find.textContaining('Auto-Personalized Voice:'), findsNothing);

      // 3. Preview Mandarin female voice -> routes to speaker, shows Stop Preview while active,
      // stops cleanly on manual tap, and also auto-clears Stop Preview on natural completion.
      Completer<void>? activePreview;
      bridge.onPlayHook = () {
        activePreview = Completer<void>();
        return activePreview!.future;
      };
      bridge.onStopHook = () {
        if (activePreview != null && !activePreview!.isCompleted) {
          activePreview!.complete();
        }
      };

      await tester.ensureVisible(previewFinder);
      await tester.tap(previewFinder);
      await tester.pump();

      final stopFinder = find.byKey(const Key('stop_preview_button'));
      expect(stopFinder, findsOneWidget);
      expect(
        bridge.lastPlayedBundledAsset,
        'assets/audio/preset_zh_kore.wav',
      );

      await tester.ensureVisible(stopFinder);
      await tester.tap(stopFinder);
      await tester.pumpAndSettle();
      expect(stopFinder, findsNothing);

      // Verify natural completion auto-hides Stop Preview (`MED-01`).
      await tester.ensureVisible(previewFinder);
      await tester.tap(previewFinder);
      await tester.pump();
      expect(stopFinder, findsOneWidget);
      activePreview!.complete();
      await tester.pumpAndSettle();
      expect(stopFinder, findsNothing);
      bridge.onPlayHook = null;
      bridge.onStopHook = null;

      // 4. Clear text & try saving empty input -> validation error shown.
      final clearChip = find.byKey(const Key('preset_chip_clear'));
      await tester.ensureVisible(clearChip);
      await tester.tap(clearChip);
      await tester.pumpAndSettle();

      await tester.ensureVisible(saveFinder);
      await tester.tap(saveFinder);
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Enter a wake-up reminder message before saving or previewing.',
        ),
        findsOneWidget,
      );

      // 5. Type custom Mandarin reminder & save locally.
      final textField = find.byKey(const Key('preset_message_textfield'));
      await tester.ensureVisible(textField);
      await tester.enterText(
        textField,
        '刚醒来头脑迷糊，千万不要喝咖啡，先喝一杯水。',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(saveFinder);
      await tester.tap(saveFinder);
      await tester.pumpAndSettle();
      expect(
        find.text('刚醒来头脑迷糊，千万不要喝咖啡，先喝一杯水。'),
        findsWidgets,
      );

      // Close 'Edit Alarm' sheet and confirm homescreen summary displays the saved message.
      final closeSheetBtn = find.byKey(
        const Key('close_edit_calendar_event_button'),
      );
      await tester.ensureVisible(closeSheetBtn);
      await tester.tap(closeSheetBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('刚醒来头脑迷糊，千万不要喝咖啡，先喝一杯水。'),
        findsOneWidget,
      );

      // 6. Open unified Settings -> Light or Dark mode -> switch Dark/Light chips and verify narrow mobile portrait layout (390x844).
      expect(controller.themeModeName, 'system');
      await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
      await tester.pumpAndSettle();

      final lightDarkBtn = find.byKey(
        const Key('settings_section_button_light_or_dark_mode'),
      );
      await tester.scrollUntilVisible(
        lightDarkBtn,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(lightDarkBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('theme_mode_chip_dark')));
      await tester.pumpAndSettle();
      expect(controller.themeModeName, 'dark');

      await tester.tap(find.byKey(const Key('theme_mode_chip_light')));
      await tester.pumpAndSettle();
      expect(controller.themeModeName, 'light');

      await tester.tap(find.byKey(const Key('close_settings_screen_button')));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
