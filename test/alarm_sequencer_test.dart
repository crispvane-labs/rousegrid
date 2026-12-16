import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/src/alarm/alarm_chime_generator.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_screen.dart';
import 'package:rousegrid/src/voice/preset_message_model.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('AlarmChimeGenerator non-verbal 2-sound WAV synthesis', () {
    test('produces valid 24kHz mono RIFF WAV with two distinct non-verbal tones separated by silence', () {
      final wav = AlarmChimeGenerator.buildTwoNonVerbalSoundsPairWav();
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');

      final bd = ByteData.sublistView(wav);
      expect(bd.getUint32(24, Endian.little), 24000);
      expect(bd.getUint16(22, Endian.little), 1);
      expect(bd.getUint16(34, Endian.little), 16);

      // Verify Tone A region (around 0.05s) is audible, inter-tone gap (around 0.34s) is digital silence,
      // and Tone B region (around 0.45s) is audible.
      int maxAbsInRange(double startSec, double endSec) {
        final startSample = (startSec * 24000).round();
        final endSample = (endSec * 24000).round();
        int peak = 0;
        for (int s = startSample; s < endSample; s++) {
          final val = bd.getInt16(44 + s * 2, Endian.little).abs();
          if (val > peak) peak = val;
        }
        return peak;
      }

      expect(maxAbsInRange(0.03, 0.12), greaterThan(5000)); // Sound 1 active
      expect(maxAbsInRange(0.30, 0.38), equals(0)); // Clean silence between Sound 1 & Sound 2
      expect(maxAbsInRange(0.42, 0.55), greaterThan(5000)); // Sound 2 active
    });
  });

  group('AlarmSequencerController deterministic sequence & 2s loop', () {
    test('repeats [2x2 non-verbal chimes -> 2s pause -> spoken message -> 2s pause] cycle deterministically', () async {
      final bridge = FakeVoicePlatformBridge();
      final recordedPauses = <Duration>[];

      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (duration, _) async {
          recordedPauses.add(duration);
          bridge.eventTrace.add('pause:${duration.inMilliseconds}ms');
        },
      );

      await alarm.triggerAlarm(
        presetMessage: PresetMessageModel.defaultMandarinCoffeeMessage,
        maxSpokenLoopsForTesting: 3,
      );

      final tone1Len = AlarmChimeGenerator.buildFirstNonVerbalToneWav().length;
      final tone2Len = AlarmChimeGenerator.buildSecondNonVerbalToneWav().length;
      expect(
        bridge.eventTrace,
        equals([
          // Cycle 1: 2 non-verbal sounds twice (Tone 1, Tone 2, Tone 1, Tone 2) -> 2s pause -> spoken message -> 2s pause
          'wavBytes:$tone1Len:wait=true',
          'wavBytes:$tone2Len:wait=true',
          'wavBytes:$tone1Len:wait=true',
          'wavBytes:$tone2Len:wait=true',
          'pause:2000ms',
          'bundled:assets/audio/preset_zh_kore.wav:wait=true',
          'pause:2000ms',
          // Cycle 2: 2 non-verbal sounds twice -> 2s pause -> spoken message -> 2s pause
          'wavBytes:$tone1Len:wait=true',
          'wavBytes:$tone2Len:wait=true',
          'wavBytes:$tone1Len:wait=true',
          'wavBytes:$tone2Len:wait=true',
          'pause:2000ms',
          'bundled:assets/audio/preset_zh_kore.wav:wait=true',
          'pause:2000ms',
          // Cycle 3: 2 non-verbal sounds twice -> 2s pause -> spoken message -> stop
          'wavBytes:$tone1Len:wait=true',
          'wavBytes:$tone2Len:wait=true',
          'wavBytes:$tone1Len:wait=true',
          'wavBytes:$tone2Len:wait=true',
          'pause:2000ms',
          'bundled:assets/audio/preset_zh_kore.wav:wait=true',
          'stopPlayback',
        ]),
      );
      expect(
        recordedPauses,
        equals(List<Duration>.filled(5, const Duration(seconds: 2))),
      );
      expect(alarm.isRinging, isFalse);
      expect(alarm.spokenLoopCount, 3);
    });

    test('loops custom multilingual text via on-device native female voice and cancels immediately on stopAlarm during 2s pause', () async {
      final bridge = FakeVoicePlatformBridge();
      int pauseCallCount = 0;
      final postSpeakPauseEntered = Completer<void>();

      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (duration, cancelSignal) async {
          expect(duration, const Duration(seconds: 2));
          pauseCallCount += 1;
          if (pauseCallCount == 1) {
            // Allow post-chime 2-second pause to finish so speech executes.
            return;
          }
          if (!postSpeakPauseEntered.isCompleted) {
            postSpeakPauseEntered.complete();
          }
          await cancelSignal;
        },
      );

      final runFuture = alarm.triggerAlarm(
        presetMessage: '朝起きてすぐにコーヒーを飲まないでください',
      );

      await postSpeakPauseEntered.future;
      expect(alarm.isRinging, isTrue);
      expect(alarm.phase, AlarmRingPhase.twoSecondPause);
      expect(alarm.activeAlarmLanguage.bcp47Tag, 'ja-JP');
      expect(alarm.spokenLoopCount, 1);

      await alarm.stopAlarm();
      await runFuture;

      expect(alarm.isRinging, isFalse);
      expect(alarm.phase, AlarmRingPhase.idle);
      expect(
        alarm.lastCompletedSummary,
        contains('Alarm stopped after 1 spoken reminder repetition.'),
      );
    });

    test('recovers cleanly without hanging if speaker output throws PlatformException', () async {
      final bridge = FakeVoicePlatformBridge()
        ..errorToThrowOnPlay = PlatformException(
          code: 'AUDIO_SESSION_FAILED',
          message: 'Speaker busy',
        );
      final alarm = AlarmSequencerController(bridge: bridge);

      await alarm.triggerAlarm(
        presetMessage: PresetMessageModel.defaultEnglishCoffeeMessage,
      );

      expect(alarm.isRinging, isFalse);
      expect(alarm.errorBanner, contains('Alarm speaker output interrupted'));
    });

    test('serializes concurrent re-entrant triggerAlarm calls without leaking duplicate sessions', () async {
      final bridge = FakeVoicePlatformBridge();
      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (d, _) async {},
      );

      await Future.wait([
        alarm.triggerAlarm(
          presetMessage: PresetMessageModel.defaultEnglishCoffeeMessage,
          maxSpokenLoopsForTesting: 1,
        ),
        alarm.triggerAlarm(
          presetMessage: PresetMessageModel.defaultMandarinCoffeeMessage,
          maxSpokenLoopsForTesting: 1,
        ),
      ]);

      expect(alarm.isRinging, isFalse);
      expect(alarm.activeAlarmLanguage.bcp47Tag, 'zh-CN');
      expect(alarm.spokenLoopCount, 1);
    });

    test('dispose() mid-ring immediately stops native audio hardware output', () async {
      final bridge = FakeVoicePlatformBridge();
      final pauseEntered = Completer<void>();
      final alarm = AlarmSequencerController(
        bridge: bridge,
        pauseScheduler: (_, cancelSignal) async {
          if (!pauseEntered.isCompleted) pauseEntered.complete();
          await cancelSignal;
        },
      );

      final runFuture = alarm.triggerAlarm(
        presetMessage: PresetMessageModel.defaultEnglishCoffeeMessage,
      );
      await pauseEntered.future;
      expect(alarm.isRinging, isTrue);

      alarm.dispose();
      await runFuture;
      await Future<void>.delayed(Duration.zero);

      expect(bridge.stopCalls, greaterThanOrEqualTo(1));
    });
  });

  testWidgets(
    'Homescreen removes idle Wake-Up Alarm Audio Loop card while active ringing card keeps >=64dp STOP ALARM button',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge();
      final playGate = Completer<void>();
      bridge.onPlayHook = () => playGate.future;

      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();
      final alarmController = AlarmSequencerController(bridge: bridge);

      await tester.pumpWidget(
        MaterialApp(
          home: PresetMessageScreen(
            controller: controller,
            alarmController: alarmController,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Idle 'Wake-Up Alarm Audio Loop' card & manual trigger button are completely removed.
      expect(find.byKey(const Key('idle_alarm_sequencer_card')), findsNothing);
      expect(find.byKey(const Key('trigger_alarm_button')), findsNothing);
      expect(find.text('Wake-Up Alarm Audio Loop'), findsNothing);
      expect(find.byKey(const Key('synced_device_volume_text')), findsNothing);

      // When a scheduled Daily Wake-Up Alarm fires, the high-contrast active card appears.
      unawaited(
        alarmController.triggerAlarm(
          presetMessage: controller.activeSavedMessage,
          presetMessages: controller.activeAlarmMessages,
          maxAlertMinutes: controller.maxAlertMinutes,
          outputMode: controller.alarmOutputMode,
        ),
      );
      await tester.pump();
      await tester.pump();

      // Active ringing card & high-contrast 64dp STOP ALARM button appear.
      expect(find.byKey(const Key('active_alarm_ringing_card')), findsOneWidget);
      expect(
        find.textContaining('Ringing 2 non-verbal alarm sounds (1 of 2)'),
        findsOneWidget,
      );
      final stopButton = find.byKey(const Key('stop_alarm_button'));
      expect(stopButton, findsOneWidget);
      expect(tester.getSize(stopButton).height, greaterThanOrEqualTo(64));

      // Tapping STOP ALARM halts immediately and hides the active ringing card without restoring an idle loop card.
      await tester.tap(stopButton);
      playGate.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('active_alarm_ringing_card')), findsNothing);
      expect(find.byKey(const Key('idle_alarm_sequencer_card')), findsNothing);
      alarmController.dispose();
      controller.dispose();
    },
  );
}
