import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_chime_generator.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

import 'preset_message_unit_test.dart';

class _NoopTimerHandle implements CancellableTimerHandle {
  @override
  void cancel() {}
}

void main() {
  group('AlarmOutputMode model & storage mapping', () {
    test('maps storage values and audio/vibration capabilities accurately', () {
      expect(AlarmOutputMode.fromStorage(null), AlarmOutputMode.audibleOnly);
      expect(
        AlarmOutputMode.fromStorage('audible_only'),
        AlarmOutputMode.audibleOnly,
      );
      expect(
        AlarmOutputMode.fromStorage('audible_and_vibration'),
        AlarmOutputMode.audibleAndVibration,
      );
      expect(
        AlarmOutputMode.fromStorage('vibration_only'),
        AlarmOutputMode.vibrationOnly,
      );

      expect(AlarmOutputMode.audibleOnly.playsAudio, isTrue);
      expect(AlarmOutputMode.audibleOnly.triggersVibration, isFalse);

      expect(AlarmOutputMode.audibleAndVibration.playsAudio, isTrue);
      expect(AlarmOutputMode.audibleAndVibration.triggersVibration, isTrue);

      expect(AlarmOutputMode.vibrationOnly.playsAudio, isFalse);
      expect(AlarmOutputMode.vibrationOnly.triggersVibration, isTrue);
    });
  });

  group('AlarmSequencerController 3-way output mode behavior', () {
    test('Audible Only mode emits speaker audio with zero vibration pulses', () async {
      final bridge = FakeVoicePlatformBridge();
      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (d, _) async {
          bridge.eventTrace.add('pause:${d.inMilliseconds}ms');
        },
      );

      await alarm.triggerAlarm(
        presetMessage: PresetMessageModel.defaultEnglishCoffeeMessage,
        outputMode: AlarmOutputMode.audibleOnly,
        maxSpokenLoopsForTesting: 2,
      );

      expect(bridge.vibrationPulseCalls, 0);
      expect(bridge.stopVibrationCalls, 0);
      expect(bridge.playedWavBytesCount, 8);
      expect(bridge.lastPlayedBundledAsset, PresetMessageModel.bundledEnglishAsset);
    });

    test('Audible + Vibration mode synchronizes vibration pulses with 2x2 chimes and spoken repetitions', () async {
      final bridge = FakeVoicePlatformBridge();
      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (d, _) async {
          bridge.eventTrace.add('pause:${d.inMilliseconds}ms');
        },
      );

      await alarm.triggerAlarm(
        presetMessage: PresetMessageModel.defaultMandarinCoffeeMessage,
        outputMode: AlarmOutputMode.audibleAndVibration,
        maxSpokenLoopsForTesting: 2,
      );

      final tone1Len = AlarmChimeGenerator.buildFirstNonVerbalToneWav().length;
      final tone2Len = AlarmChimeGenerator.buildSecondNonVerbalToneWav().length;
      expect(
        bridge.eventTrace,
        equals([
          // Cycle 1: 4 audible alarm tones, each paired simultaneously with 1 vibration (1 vibration per tone)
          'vibratePulse',
          'wavBytes:$tone1Len:wait=true',
          'vibratePulse',
          'wavBytes:$tone2Len:wait=true',
          'vibratePulse',
          'wavBytes:$tone1Len:wait=true',
          'vibratePulse',
          'wavBytes:$tone2Len:wait=true',
          'pause:2000ms',
          'bundled:assets/audio/preset_zh_kore.wav:wait=true',
          'pause:2000ms',
          // Cycle 2: same 1-vibration-per-audible-tone principle in the repeating alarm loop
          'vibratePulse',
          'wavBytes:$tone1Len:wait=true',
          'vibratePulse',
          'wavBytes:$tone2Len:wait=true',
          'vibratePulse',
          'wavBytes:$tone1Len:wait=true',
          'vibratePulse',
          'wavBytes:$tone2Len:wait=true',
          'pause:2000ms',
          'bundled:assets/audio/preset_zh_kore.wav:wait=true',
          'stopVibration',
          'stopPlayback',
        ]),
      );
      expect(bridge.vibrationPulseCalls, 8);
    });

    test('Vibration Only mode emits strictly zero speaker audio calls and enforces max time limit cutoff', () async {
      final bridge = FakeVoicePlatformBridge();
      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (d, _) async {
          bridge.eventTrace.add('pause:${d.inMilliseconds}ms');
        },
      );

      await alarm.triggerAlarm(
        presetMessage: PresetMessageModel.defaultEnglishCoffeeMessage,
        outputMode: AlarmOutputMode.vibrationOnly,
        maxSpokenLoopsForTesting: 2,
      );

      // Zero speaker audio calls of any kind!
      expect(bridge.playedWavBytesCount, 0);
      expect(bridge.lastPlayedBundledAsset, isNull);
      expect(bridge.lastPlayedCachedWav, isNull);
      expect(bridge.lastOnDeviceText, isNull);
      expect(bridge.stopCalls, 0);

      // 2 cycles x (2 chime pulses + 1 spoken-phase pulse) = 6 vibration pulses + 1 stopVibration.
      expect(bridge.vibrationPulseCalls, 6);
      expect(bridge.stopVibrationCalls, 1);
      expect(
        alarm.lastCompletedSummary,
        'Vibration-only alarm stopped after 2 vibration cycles.',
      );

      // Also verify automatic time-limit cutoff in Vibration Only mode.
      VoidCallback? fireCutoff;
      final pauseGate = Completer<void>();
      final alarmCutoff = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (_, cancelSignal) async {
          if (!pauseGate.isCompleted) pauseGate.complete();
          await cancelSignal;
        },
        maxDurationTimerFactory: (_, onExpired) {
          fireCutoff = onExpired;
          return _NoopTimerHandle();
        },
      );

      final future = alarmCutoff.triggerAlarm(
        presetMessage: PresetMessageModel.defaultEnglishCoffeeMessage,
        outputMode: AlarmOutputMode.vibrationOnly,
        maxAlertMinutes: 5,
      );
      await pauseGate.future;
      fireCutoff!();
      await future;

      expect(
        alarmCutoff.lastCompletedSummary,
        'Vibration-only alert automatically stopped after reaching the 5-minute max time limit.',
      );
    });
  });

  testWidgets(
    'Feature 4 UI toggles all 3 output modes, persists selection, and triggers silent Vibration Only alert cleanly',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge();
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      await tester.pumpWidget(RousegridApp(controller: controller));
      await tester.pumpAndSettle();

      // 1. Default Audible Only shown; all 3 toggle rows meet >= 48dp height.
      expect(find.text('Alarm Output Mode: Audible Only'), findsOneWidget);
      final audibleTile = find.byKey(const Key('output_mode_audible_only'));
      final bothTile = find.byKey(
        const Key('output_mode_audible_and_vibration'),
      );
      final vibOnlyTile = find.byKey(const Key('output_mode_vibration_only'));

      await tester.ensureVisible(bothTile);
      expect(tester.getSize(audibleTile).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(bothTile).height, greaterThanOrEqualTo(48));

      // 2. Toggle to Audible + Vibration -> persists locally.
      await tester.tap(bothTile);
      await tester.pumpAndSettle();
      expect(
        find.text('Alarm Output Mode: Audible + Vibration'),
        findsOneWidget,
      );
      expect(
        bridge.storage['rousegrid.alarm_output_mode.v1'],
        'audible_and_vibration',
      );

      // 3. Toggle to Vibration Only -> persists locally -> trigger alarm -> 0 audio calls!
      await tester.ensureVisible(vibOnlyTile);
      await tester.tap(vibOnlyTile);
      await tester.pumpAndSettle();
      expect(find.text('Alarm Output Mode: Vibration Only'), findsOneWidget);
      expect(
        bridge.storage['rousegrid.alarm_output_mode.v1'],
        'vibration_only',
      );

      final triggerBtn = find.byKey(const Key('trigger_alarm_button'));
      await tester.ensureVisible(triggerBtn);
      await tester.tap(triggerBtn);
      await tester.pump();

      expect(
        find.textContaining('Mode: Vibration Only (0 dB Silent Speaker)'),
        findsOneWidget,
      );
      expect(bridge.playedWavBytesCount, 0);
      expect(bridge.vibrationPulseCalls, greaterThanOrEqualTo(1));

      final stopBtn = find.byKey(const Key('stop_alarm_button'));
      await tester.ensureVisible(stopBtn);
      await tester.tap(stopBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('idle_alarm_sequencer_card')), findsOneWidget);
    },
  );
}
