import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rousegrid/src/alarm/alarm_chime_generator.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/alarm/alarm_schedule_coordinator.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/alarm/daily_alarm_schedule_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

class _SimultaneousToneVibrationProbeBridge extends FakeVoicePlatformBridge {
  int inFlightVibrations = 0;
  int tonesStartedSimultaneouslyWithSingleVibration = 0;
  int spokenSegmentsStartedWithVibration = 0;

  @override
  Future<void> triggerVibrationPulse({int? durationMs}) async {
    inFlightVibrations += 1;
    await super.triggerVibrationPulse(durationMs: durationMs);
  }

  @override
  Future<void> playWavBytes(
    Uint8List wavBytes, {
    bool waitForCompletion = false,
  }) async {
    // Each audible alarm tone must pair 1-to-1 simultaneously with exactly 1 single vibration!
    expect(inFlightVibrations, 1);
    tonesStartedSimultaneouslyWithSingleVibration += 1;
    inFlightVibrations = 0;
    await super.playWavBytes(wavBytes, waitForCompletion: waitForCompletion);
  }

  @override
  Future<void> playBundledAsset(
    String assetPath, {
    bool waitForCompletion = false,
  }) async {
    if (inFlightVibrations > 0) {
      spokenSegmentsStartedWithVibration += 1;
    }
    await super.playBundledAsset(
      assetPath,
      waitForCompletion: waitForCompletion,
    );
  }
}

void main() {
  group(
    'Audible + Vibration — 1 Simultaneous Vibration Paired With Each Audible Alarm Tone (Wake-Up Alarm Audio Loop & Daily Wake-Up Alarm)',
    () {
      test(
        'Wake-Up Alarm Audio Loop pairs 1 single simultaneous vibration with each audible alarm tone across initial ring and repeating alarm loop cycles',
        () async {
          final bridge = _SimultaneousToneVibrationProbeBridge();
          final sequencer = AlarmSequencerController(
            bridge: bridge,
            pauseScheduler: (_, _) async {},
          );

          await sequencer.triggerAlarm(
            presetMessage:
                'Do not drink coffee first thing — drink a full glass of water.',
            outputMode: AlarmOutputMode.audibleAndVibration,
            maxSpokenLoopsForTesting: 3,
          );

          // 3 repeating alarm loop cycles * 4 audible alarm tones per cycle = 12 audible tones
          // paired simultaneously 1-for-1 with 12 single vibrations!
          expect(bridge.playedWavBytesCount, 12);
          expect(bridge.vibrationPulseCalls, 12);
          expect(bridge.tonesStartedSimultaneouslyWithSingleVibration, 12);
          expect(bridge.spokenSegmentsStartedWithVibration, 0);
          expect(
            bridge.vibrationPulseDurationsMs,
            equals(<int?>[
              AlarmChimeGenerator.toneADurationMs,
              AlarmChimeGenerator.toneBDurationMs,
              AlarmChimeGenerator.toneADurationMs,
              AlarmChimeGenerator.toneBDurationMs,
              AlarmChimeGenerator.toneADurationMs,
              AlarmChimeGenerator.toneBDurationMs,
              AlarmChimeGenerator.toneADurationMs,
              AlarmChimeGenerator.toneBDurationMs,
              AlarmChimeGenerator.toneADurationMs,
              AlarmChimeGenerator.toneBDurationMs,
              AlarmChimeGenerator.toneADurationMs,
              AlarmChimeGenerator.toneBDurationMs,
            ]),
          );

          sequencer.dispose();
        },
      );

      test(
        'Daily Wake-Up Alarm fires with Audible + Vibration and pairs 1 simultaneous vibration with each audible alarm tone in the scheduled alarm loop',
        () async {
          final bridge = _SimultaneousToneVibrationProbeBridge();
          DateTime simulatedClock = DateTime(2026, 12, 17, 6, 59, 0);
          final fourthToneReached = Completer<void>();
          int observedTones = 0;

          bridge.onPlayHook = () async {
            observedTones += 1;
            if (observedTones == 4 && !fourthToneReached.isCompleted) {
              fourthToneReached.complete();
            }
          };

          final presetController = PresetMessageController(bridge: bridge);
          await presetController.initialize();
          await presetController.applyCalendarEventAlarmConfig(
            schedule: const DailyAlarmSchedule(
              hour: 7,
              minute: 0,
              isEnabled: true,
            ),
            alertChoice: DiemleafAlarmAlertChoice.notifyWithAlarmAndVibration,
          );
          expect(
            presetController.alarmOutputMode,
            AlarmOutputMode.audibleAndVibration,
          );

          final sequencer = AlarmSequencerController(
            bridge: bridge,
            pauseScheduler: (_, cancelSignal) async {
              await cancelSignal;
            },
          );
          final coordinator = AlarmScheduleCoordinator(
            presetController: presetController,
            alarmController: sequencer,
            nowProvider: () => simulatedClock,
          );

          // Advance wall-clock to 07:00:00 -> Daily Wake-Up Alarm fires automatically!
          simulatedClock = DateTime(2026, 12, 17, 7, 0, 0);
          coordinator.checkAndFireIfDue();

          await fourthToneReached.future;
          expect(sequencer.isRinging, isTrue);
          expect(bridge.playedWavBytesCount, 4);
          expect(bridge.vibrationPulseCalls, 4);
          expect(bridge.tonesStartedSimultaneouslyWithSingleVibration, 4);
          expect(
            bridge.vibrationPulseDurationsMs,
            equals(<int?>[280, 360, 280, 360]),
          );

          await sequencer.stopAlarm();
          coordinator.dispose();
          sequencer.dispose();
          presetController.dispose();
        },
      );
    },
  );
}
