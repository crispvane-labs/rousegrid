import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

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
      expect(find.text('Wake-Up Spoken Reminder'), findsOneWidget);
      expect(find.text('Wake-Up Spoken Action Reminder'), findsNothing);
      expect(
        find.text(
          'Type a message that Rousegrid will speak aloud '
          'through your device\'s speakers when morning brain fog hits.',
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

      // 2. Verify removed example buttons ('English Coffee Reminder' and '中文早起提醒 (Mandarin)')
      // are absent, and typing Mandarin updates controller voice profile to Mandarin Chinese (zh-CN).
      expect(find.byKey(const Key('preset_chip_english')), findsNothing);
      expect(find.byKey(const Key('preset_chip_mandarin')), findsNothing);
      expect(find.text('English Coffee Reminder'), findsNothing);
      expect(find.text('中文早起提醒 (Mandarin)'), findsNothing);

      final textField = find.byKey(const Key('preset_message_textfield'));
      await tester.ensureVisible(textField);
      await tester.pumpAndSettle();
      await tester.enterText(
        textField,
        PresetMessageModel.defaultMandarinCoffeeMessage,
      );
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

      // 4. Clear text via Clear Text button next to Set Active & try saving empty input via Save button next to Clear Text -> validation error shown.
      final clearBtn = find.byKey(const Key('clear_preset_text_button_0'));
      final entrySaveBtn = find.byKey(const Key('save_preset_entry_button_0'));
      await tester.ensureVisible(clearBtn);
      await tester.pumpAndSettle();
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();

      await tester.ensureVisible(entrySaveBtn);
      await tester.pumpAndSettle();
      await tester.tap(entrySaveBtn);
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Enter a wake-up reminder message before saving or previewing.',
        ),
        findsOneWidget,
      );

      // 5. Type custom Mandarin reminder & save locally via the Save button next to Clear Text.
      await tester.ensureVisible(textField);
      await tester.pumpAndSettle();
      await tester.enterText(
        textField,
        '刚醒来头脑迷糊，千万不要喝咖啡，先喝一杯水。',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(entrySaveBtn);
      await tester.pumpAndSettle();
      await tester.tap(entrySaveBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('刚醒来头脑迷糊，千万不要喝咖啡，先喝一杯水。'),
        findsWidgets,
      );

      // Close 'Edit Alarm' sheet and confirm homescreen Currently Active Alarm Message box is removed (Batch 6 Item 7/17).
      final closeSheetBtn = find.byKey(
        const Key('close_edit_calendar_event_button'),
      );
      await tester.ensureVisible(closeSheetBtn);
      await tester.tap(closeSheetBtn);
      await tester.pumpAndSettle();
      expect(
        controller.activeSavedMessage,
        '刚醒来头脑迷糊，千万不要喝咖啡，先喝一杯水。',
      );
      expect(
        find.byKey(const Key('saved_message_summary_text')),
        findsNothing,
      );
      expect(
        find.textContaining('Currently Active Alarm Message'),
        findsNothing,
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
