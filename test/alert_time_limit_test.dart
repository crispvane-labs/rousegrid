import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/alarm/alert_time_limit_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

import 'preset_message_unit_test.dart';

class _FakeCutoffTimerHandle implements CancellableTimerHandle {
  int cancelCalls = 0;

  @override
  void cancel() {
    cancelCalls++;
  }
}

void main() {
  group('AlertTimeLimitModel 30-min default, validation & number pad keys', () {
    test('defaults to 30 minutes and formats labels and countdowns accurately', () {
      expect(AlertTimeLimitModel.defaultMinutes, 30);
      expect(AlertTimeLimitModel.summaryLabel(30), '30 mins (Default)');
      expect(AlertTimeLimitModel.summaryLabel(1), '1 min');
      expect(AlertTimeLimitModel.summaryLabel(45), '45 mins');
      expect(AlertTimeLimitModel.formatCountdown(1800), '30:00');
      expect(AlertTimeLimitModel.formatCountdown(65), '01:05');
      expect(AlertTimeLimitModel.formatCountdown(0), '00:00');
    });

    test('validates empty, zero, out-of-range (>180), and valid minute strings', () {
      expect(AlertTimeLimitModel.validateDigits('').isValid, isFalse);
      expect(AlertTimeLimitModel.validateDigits('0').isValid, isFalse);
      expect(AlertTimeLimitModel.validateDigits('000').isValid, isFalse);
      expect(AlertTimeLimitModel.validateDigits('181').isValid, isFalse);

      final v1 = AlertTimeLimitModel.validateDigits('1');
      expect(v1.isValid, isTrue);
      expect(v1.minutes, 1);

      final v30 = AlertTimeLimitModel.validateDigits('30');
      expect(v30.isValid, isTrue);
      expect(v30.minutes, 30);

      final v180 = AlertTimeLimitModel.validateDigits('180');
      expect(v180.isValid, isTrue);
      expect(v180.minutes, 180);
    });

    test('applyNumberPadKey handles digits, 3-digit cap, backspace, clear, and reset', () {
      String d = '30';
      d = AlertTimeLimitModel.applyNumberPadKey(
        currentDigits: d,
        key: AlertTimeLimitModel.keyClear,
      );
      expect(d, '');
      d = AlertTimeLimitModel.applyNumberPadKey(currentDigits: d, key: '0');
      expect(d, '0');
      // Typing 5 after leading 0 normalizes to '5'.
      d = AlertTimeLimitModel.applyNumberPadKey(currentDigits: d, key: '5');
      expect(d, '5');
      d = AlertTimeLimitModel.applyNumberPadKey(currentDigits: d, key: '2');
      d = AlertTimeLimitModel.applyNumberPadKey(currentDigits: d, key: '9');
      // 4th digit is ignored (3-digit cap).
      d = AlertTimeLimitModel.applyNumberPadKey(currentDigits: d, key: '9');
      expect(d, '529');
      d = AlertTimeLimitModel.applyNumberPadKey(
        currentDigits: d,
        key: AlertTimeLimitModel.keyBackspace,
      );
      expect(d, '52');
      d = AlertTimeLimitModel.applyNumberPadKey(
        currentDigits: d,
        key: AlertTimeLimitModel.keyResetDefault,
      );
      expect(d, '30');

      // Select-all replacement: first digit replaces entire highlighted '30',
      // and Backspace deletes entire highlighted selection in one press.
      expect(
        AlertTimeLimitModel.applyNumberPadKey(
          currentDigits: '30',
          key: '2',
          isAllSelected: true,
        ),
        '2',
      );
      expect(
        AlertTimeLimitModel.applyNumberPadKey(
          currentDigits: '30',
          key: AlertTimeLimitModel.keyBackspace,
          isAllSelected: true,
        ),
        '',
      );
    });
  });

  group('AlarmSequencerController automatic max time limit cutoff', () {
    test('schedules 30-minute default cutoff and auto-stops audio alert when reached', () async {
      final bridge = FakeVoicePlatformBridge();
      final pauseEntered = Completer<void>();
      Duration? scheduledDuration;
      VoidCallback? triggerExpiration;
      final fakeHandle = _FakeCutoffTimerHandle();

      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (duration, cancelSignal) async {
          if (!pauseEntered.isCompleted) {
            pauseEntered.complete();
          }
          await cancelSignal;
        },
        maxDurationTimerFactory: (maxDuration, onExpired) {
          scheduledDuration = maxDuration;
          triggerExpiration = onExpired;
          return fakeHandle;
        },
      );

      // Start with default 30 minutes, then verify custom 15 minutes cutoff too.
      final runFuture = alarm.triggerAlarm(
        presetMessage: PresetMessageModel.defaultEnglishCoffeeMessage,
        maxAlertMinutes: 15,
      );

      await pauseEntered.future;
      expect(scheduledDuration, const Duration(minutes: 15));
      expect(alarm.isRinging, isTrue);
      expect(alarm.activeMaxAlertMinutes, 15);

      // Simulate reaching the 15-minute max time limit.
      triggerExpiration!();
      await runFuture;

      expect(alarm.isRinging, isFalse);
      expect(alarm.stoppedByMaxTimeLimit, isTrue);
      expect(alarm.remainingSeconds, 0);
      expect(
        alarm.lastCompletedSummary,
        'Audio alert automatically stopped after reaching the 15-minute max time limit.',
      );
    });

    test('manual stopAlarm cancels the max duration cutoff timer cleanly', () async {
      final bridge = FakeVoicePlatformBridge();
      final pauseEntered = Completer<void>();
      final fakeHandle = _FakeCutoffTimerHandle();
      Duration? defaultDuration;

      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (_, cancelSignal) async {
          if (!pauseEntered.isCompleted) pauseEntered.complete();
          await cancelSignal;
        },
        maxDurationTimerFactory: (maxDuration, _) {
          defaultDuration = maxDuration;
          return fakeHandle;
        },
      );

      final runFuture = alarm.triggerAlarm(
        presetMessage: PresetMessageModel.defaultEnglishCoffeeMessage,
      );
      await pauseEntered.future;

      expect(defaultDuration, const Duration(minutes: 30));
      await alarm.stopAlarm();
      await runFuture;

      expect(fakeHandle.cancelCalls, greaterThanOrEqualTo(1));
      expect(alarm.stoppedByMaxTimeLimit, isFalse);
    });
  });

  testWidgets(
    'Feature 3 UI displays 30 mins default, validates number pad input, persists custom limit, and handles short landscape viewports',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge();
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      await tester.pumpWidget(RousegridApp(controller: controller));
      await tester.pumpAndSettle();

      // 1. Standalone Max Alert Time Limit card is NOT shown on the homescreen;
      // it is nested alphabetically under Settings -> Max Alert Time Limit.
      expect(find.byKey(const Key('max_time_limit_card')), findsNothing);
      expect(
        find.text('Max Alert Time Limit: 30 mins (Default)'),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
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
        140,
        scrollable: settingsScrollable,
      );
      await tester.ensureVisible(maxLimitSectionBtn);
      await tester.pumpAndSettle();
      await tester.tap(maxLimitSectionBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Max Alert Time Limit: 30 mins (Default)'),
        findsOneWidget,
      );

      // 2. Open number pad dialog from Settings -> Max Alert Time Limit.
      final openPadBtn = find.byKey(const Key('open_number_pad_button'));
      await tester.scrollUntilVisible(
        openPadBtn,
        120,
        scrollable: settingsScrollable,
      );
      await tester.ensureVisible(openPadBtn);
      await tester.pumpAndSettle();
      expect(tester.getSize(openPadBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(openPadBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('number_pad_display_text')), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('numpad_key_1'))).height,
        greaterThanOrEqualTo(48),
      );

      // 3. Clear & try saving empty -> validation error displayed inside number pad.
      await tester.ensureVisible(find.byKey(const Key('numpad_key_clear')));
      await tester.tap(find.byKey(const Key('numpad_key_clear')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('numpad_save_button')));
      await tester.tap(find.byKey(const Key('numpad_save_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('number_pad_error_text')), findsOneWidget);

      // 4. Enter 0 & try saving -> validation error displayed.
      await tester.ensureVisible(find.byKey(const Key('numpad_key_0')));
      await tester.tap(find.byKey(const Key('numpad_key_0')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('numpad_save_button')));
      await tester.tap(find.byKey(const Key('numpad_save_button')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('must be at least 1 minute'),
        findsOneWidget,
      );

      // 5. Enter 15 via number pad digits 1 and 5 -> Save -> persists locally.
      await tester.ensureVisible(find.byKey(const Key('numpad_key_1')));
      await tester.tap(find.byKey(const Key('numpad_key_1')));
      await tester.tap(find.byKey(const Key('numpad_key_5')));
      await tester.pumpAndSettle();
      expect(find.text('15'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('numpad_save_button')));
      await tester.tap(find.byKey(const Key('numpad_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Max Alert Time Limit: 15 mins'), findsOneWidget);
      expect(bridge.storage['rousegrid.max_alert_minutes.v1'], '15');

      // 6. Verify short landscape viewport (800x420) renders dialog without overflow and Reset to 30 mins works.
      tester.view.physicalSize = const Size(800, 420);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        openPadBtn,
        80,
        scrollable: settingsScrollable,
      );
      await tester.ensureVisible(openPadBtn);
      await tester.pumpAndSettle();
      await tester.tap(openPadBtn);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final resetBtn = find.byKey(const Key('numpad_reset_30_button'));
      await tester.ensureVisible(resetBtn);
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();

      final saveBtn = find.byKey(const Key('numpad_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(
        find.text('Max Alert Time Limit: 30 mins (Default)'),
        findsOneWidget,
      );
      expect(bridge.storage['rousegrid.max_alert_minutes.v1'], '30');
    },
  );

  testWidgets(
    'Feature 4 of 14: Set Max Alert Time Limit pane auto-highlights (select all) minute number when active and replaces selection on first digit',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge();
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();
      await controller.setThemeModeName('light');

      await tester.pumpWidget(RousegridApp(controller: controller));
      await tester.pumpAndSettle();

      // Open Settings -> Max Alert Time Limit -> Set Max Time Limit (Number Pad).
      await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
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
        140,
        scrollable: settingsScrollable,
      );
      await tester.ensureVisible(maxLimitSectionBtn);
      await tester.pumpAndSettle();
      await tester.tap(maxLimitSectionBtn);
      await tester.pumpAndSettle();

      final openPadBtn = find.byKey(const Key('open_number_pad_button'));
      await tester.scrollUntilVisible(
        openPadBtn,
        120,
        scrollable: settingsScrollable,
      );
      await tester.ensureVisible(openPadBtn);
      await tester.pumpAndSettle();
      await tester.tap(openPadBtn);
      await tester.pumpAndSettle();

      // 1. Minute value '30' is auto-highlighted (Select All) immediately on pane open.
      Container highlightBox() => tester.widget<Container>(
        find.byKey(const Key('minute_select_all_highlight')),
      );

      String readoutText() => tester
          .widget<Text>(find.byKey(const Key('number_pad_display_text')))
          .data!;

      expect(readoutText(), '30');
      expect(
        (highlightBox().decoration! as BoxDecoration).color,
        const Color(0xFF000000),
      );

      // 2. Tapping '2' then '5' WITHOUT tapping Clear replaces selected '30' -> '25'
      // and clears the select-all highlight after replacement.
      await tester.ensureVisible(find.byKey(const Key('numpad_key_2')));
      await tester.tap(find.byKey(const Key('numpad_key_2')));
      await tester.pumpAndSettle();
      expect(readoutText(), '2');
      expect(
        (highlightBox().decoration! as BoxDecoration).color,
        Colors.transparent,
      );

      await tester.ensureVisible(find.byKey(const Key('numpad_key_5')));
      await tester.tap(find.byKey(const Key('numpad_key_5')));
      await tester.pumpAndSettle();
      expect(readoutText(), '25');

      // 3. Tapping the readout box re-highlights ('Select All') '25', and Backspace clears all in 1 tap.
      await tester.tap(find.byKey(const Key('number_pad_readout_box')));
      await tester.pumpAndSettle();
      expect(
        (highlightBox().decoration! as BoxDecoration).color,
        const Color(0xFF000000),
      );

      await tester.ensureVisible(find.byKey(const Key('numpad_key_backspace')));
      await tester.tap(find.byKey(const Key('numpad_key_backspace')));
      await tester.pumpAndSettle();
      expect(find.text('—'), findsOneWidget);

      // Enter 45 and save cleanly.
      await tester.tap(find.byKey(const Key('numpad_key_4')));
      await tester.tap(find.byKey(const Key('numpad_key_5')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('numpad_save_button')));
      await tester.tap(find.byKey(const Key('numpad_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Max Alert Time Limit: 45 mins'), findsOneWidget);
      expect(bridge.storage['rousegrid.max_alert_minutes.v1'], '45');
    },
  );
}
