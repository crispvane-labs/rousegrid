import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group(
    'Item 10 of 10 — Keyboard Auto-Hide Across Homescreen, Edit Alarm, and Settings (Including Mobile TargetPlatform.android)',
    () {
      bool hasFocusedEditableText() {
        final primary = FocusManager.instance.primaryFocus;
        final ctx = primary?.context;
        if (ctx == null) return false;
        if (ctx.widget is EditableText) return true;
        return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
      }

      testWidgets(
        'auto-hides keyboard on homescreen tap-outside, collapsed expansion tile, Edit Alarm tap-outside & close-to-homescreen, and Settings search collapse/close under TargetPlatform.android',
        (WidgetTester tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.android;
          tester.view.physicalSize = const Size(1344, 2992);
          tester.view.devicePixelRatio = 2.625;

          final List<String> textInputMethods = <String>[];
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.textInput, (
                MethodCall call,
              ) async {
                textInputMethods.add(call.method);
                return null;
              });

          addTearDown(() {
            debugDefaultTargetPlatformOverride = null;
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.textInput, null);
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final bridge = FakeVoicePlatformBridge();
          final ctrl = PresetMessageController(bridge: bridge);
          await ctrl.initialize();

          await tester.pumpWidget(RousegridApp(controller: ctrl));
          await tester.pumpAndSettle();

          // 1. Batch 6 Item 15/17: Optional Studio Neural Voice Pre-Cache is migrated from homescreen to Settings.
          expect(
            find.byKey(const Key('studio_neural_expansion_tile')),
            findsNothing,
          );
          expect(
            find.text(
              'Optional: Custom Text Studio Neural Voice (Kore) Pre-Cache',
            ),
            findsNothing,
          );

          await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
          await tester.pumpAndSettle();

          final settingsScrollable = find.descendant(
            of: find.byKey(const Key('rousegrid_unified_settings_screen')),
            matching: find.byType(Scrollable),
          );
          final neuralSectionBtn = find.byKey(
            const Key(
              'settings_section_button_optional_studio_neural_voice_pre_cache',
            ),
          );
          await tester.scrollUntilVisible(
            neuralSectionBtn,
            150,
            scrollable: settingsScrollable,
          );
          await tester.ensureVisible(neuralSectionBtn);
          await tester.tap(neuralSectionBtn);
          await tester.pumpAndSettle();

          final consentSwitch = find.byKey(
            const Key('cloud_neural_consent_switch'),
          );
          await tester.ensureVisible(consentSwitch);
          await tester.tap(consentSwitch);
          await tester.pumpAndSettle();

          final apiKeyField = find.byKey(const Key('user_api_key_textfield'));
          await tester.ensureVisible(apiKeyField);
          await tester.tap(apiKeyField);
          await tester.pumpAndSettle();
          expect(hasFocusedEditableText(), isTrue);

          // Collapse the Settings section -> keyboard hides immediately!
          textInputMethods.clear();
          await tester.ensureVisible(neuralSectionBtn);
          await tester.tap(neuralSectionBtn);
          await tester.pumpAndSettle();
          expect(hasFocusedEditableText(), isFalse);
          expect(textInputMethods, contains('TextInput.hide'));

          // Close Settings back to homescreen.
          await tester.tap(
            find.byKey(const Key('close_settings_screen_button')),
          );
          await tester.pumpAndSettle();

          // 2. Edit Alarm: focus Preset Spoken Reminder Message textbox, tap non-text header -> auto-hides;
          //    focus again and close Edit Alarm back to homescreen -> keyboard hides on homescreen!
          final editAlarmBtn = find.byKey(
            const Key('pick_wake_up_time_button'),
          );
          await tester.ensureVisible(editAlarmBtn);
          await tester.tap(editAlarmBtn);
          await tester.pumpAndSettle();

          final presetField = find.byKey(const Key('preset_message_textfield'));
          await tester.ensureVisible(presetField);
          await tester.tap(presetField);
          await tester.pumpAndSettle();
          expect(hasFocusedEditableText(), isTrue);

          textInputMethods.clear();
          final presetSectionHeader = find.byKey(
            const Key('edit_alarm_preset_section_header'),
          );
          await tester.ensureVisible(presetSectionHeader);
          await tester.tap(presetSectionHeader);
          await tester.pumpAndSettle();
          expect(hasFocusedEditableText(), isFalse);
          expect(textInputMethods, contains('TextInput.hide'));

          // Focus Search Preset Messages and close Edit Alarm -> homescreen has zero stuck keyboard!
          final presetSearchField = find.byKey(
            const Key('preset_messages_search_textfield'),
          );
          await tester.ensureVisible(presetSearchField);
          await tester.tap(presetSearchField);
          await tester.pumpAndSettle();
          expect(hasFocusedEditableText(), isTrue);

          textInputMethods.clear();
          final closeEditBtn = find.byKey(
            const Key('close_edit_calendar_event_button'),
          );
          await tester.ensureVisible(closeEditBtn);
          await tester.tap(closeEditBtn);
          await tester.pumpAndSettle();
          expect(hasFocusedEditableText(), isFalse);
          expect(textInputMethods, contains('TextInput.hide'));

          // 3. Settings: open Search Settings, focus search field, collapse Search Settings -> auto-hides!
          final settingsBtn = find.byKey(
            const Key('menu_bar_settings_button'),
          );
          await tester.ensureVisible(settingsBtn);
          await tester.tap(settingsBtn);
          await tester.pumpAndSettle();

          final searchToggle = find.byKey(
            const Key('settings_search_toggle_button'),
          );
          await tester.tap(searchToggle);
          await tester.pumpAndSettle();

          final settingsSearchField = find.byKey(
            const Key('settings_search_textfield'),
          );
          await tester.tap(settingsSearchField);
          await tester.pumpAndSettle();
          expect(hasFocusedEditableText(), isTrue);

          textInputMethods.clear();
          await tester.tap(searchToggle);
          await tester.pumpAndSettle();
          expect(hasFocusedEditableText(), isFalse);
          expect(textInputMethods, contains('TextInput.hide'));

          ctrl.dispose();
        },
      );
    },
  );
}
