import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_screen.dart';

import 'preset_message_unit_test.dart';

/// Simulates the exact Android `MainActivity.kt` audio + vibrator concurrency
/// contract:
/// - `triggerVibrationPulse` sets `isMotorVibrating = true`
/// - `playWavBytes`, `playBundledAsset`, `playCachedWav`, and `speakOnDeviceFemale`
///   stop ONLY prior audio (`stopAudioPlaybackOnly`) and MUST find
///   `isMotorVibrating == true` while playing during `'Audible + Vibration'`!
/// - `stopVibration` and `stopPlayback` (`stopAllOutput`) set
///   `isMotorVibrating = false`.
class _ConcurrentAudioAndVibratorBridge extends FakeVoicePlatformBridge {
  bool isMotorVibrating = false;
  int audioSegmentsPlayedWhileVibrating = 0;

  @override
  Future<void> triggerVibrationPulse({int? durationMs}) async {
    isMotorVibrating = true;
    await super.triggerVibrationPulse(durationMs: durationMs);
  }

  @override
  Future<void> stopVibration() async {
    await super.stopVibration();
    isMotorVibrating = false;
  }

  @override
  Future<void> stopPlayback() async {
    await super.stopPlayback();
    isMotorVibrating = false;
  }

  @override
  Future<void> playWavBytes(
    Uint8List wavBytes, {
    bool waitForCompletion = false,
  }) async {
    if (isMotorVibrating) {
      audioSegmentsPlayedWhileVibrating++;
    }
    await super.playWavBytes(wavBytes, waitForCompletion: waitForCompletion);
  }

  @override
  Future<void> playBundledAsset(
    String assetPath, {
    bool waitForCompletion = false,
  }) async {
    if (isMotorVibrating) {
      audioSegmentsPlayedWhileVibrating++;
    }
    await super.playBundledAsset(
      assetPath,
      waitForCompletion: waitForCompletion,
    );
  }

  @override
  Future<void> speakOnDeviceFemale({
    required String text,
    required String bcp47Tag,
    bool waitForCompletion = false,
  }) async {
    if (isMotorVibrating) {
      audioSegmentsPlayedWhileVibrating++;
    }
    await super.speakOnDeviceFemale(
      text: text,
      bcp47Tag: bcp47Tag,
      waitForCompletion: waitForCompletion,
    );
  }
}

void main() {
  group('Item 1 of 10 — Audible + Vibration Hardware & Channel Fix', () {
    test(
      'Audible + Vibration keeps vibration active across chimes and multi-entry spoken messages until STOP ALARM',
      () async {
        final bridge = _ConcurrentAudioAndVibratorBridge();
        final sequencer = AlarmSequencerController(
          bridge: bridge,
          pauseScheduler: (_, _) async {},
        );

        await sequencer.triggerAlarm(
          presetMessages: const <String>[
            'Drink a full glass of water before touching coffee.',
            '刚醒来头脑迷糊，先喝温水，不要喝咖啡。',
          ],
          outputMode: AlarmOutputMode.audibleAndVibration,
          maxSpokenLoopsForTesting: 1,
        );

        // 4 individual audible alarm tones per cycle = 4 simultaneous single vibrations (1 vibration per tone)!
        expect(bridge.vibrationPulseCalls, 4);
        expect(
          bridge.vibrationPulseDurationsMs,
          equals(<int?>[280, 360, 280, 360]),
        );
        expect(bridge.audioSegmentsPlayedWhileVibrating, greaterThanOrEqualTo(4));
        // After maxSpokenLoopsForTesting calls stopAlarm(), motor is cleanly stopped.
        expect(bridge.isMotorVibrating, isFalse);
        expect(bridge.stopVibrationCalls, greaterThanOrEqualTo(1));

        sequencer.dispose();
      },
    );

    test(
      'Android MainActivity.kt & RousegridAlarmScheduler.kt isolate audio stop from cancelVibration and dedicate immutable vibration channel IDs',
      () {
        final mainActivitySource = File(
          'android/app/src/main/kotlin/com/crispvanelabs/rousegrid/MainActivity.kt',
        ).readAsStringSync();
        expect(
          mainActivitySource,
          contains('private fun stopAudioPlaybackOnly()'),
        );
        expect(
          mainActivitySource,
          contains('builder.setHapticChannelsMuted(false)'),
        );

        // Extract playAudioFileOnSpeaker block and verify it calls stopAudioPlaybackOnly()
        // rather than stopAllOutput() (which previously cancelled active vibration in < 1 ms).
        final playSpeakerIdx = mainActivitySource.indexOf(
          'private fun playAudioFileOnSpeaker(',
        );
        expect(playSpeakerIdx, greaterThan(0));
        final playSpeakerSnippet = mainActivitySource.substring(
          playSpeakerIdx,
          playSpeakerIdx + 260,
        );
        expect(playSpeakerSnippet, contains('stopAudioPlaybackOnly()'));
        expect(playSpeakerSnippet, isNot(contains('stopAllOutput()')));

        expect(
          mainActivitySource,
          contains('VibrationEffect.createOneShot(clampedMs, 255)'),
        );

        final schedulerSource = File(
          'android/app/src/main/kotlin/com/crispvanelabs/rousegrid/RousegridAlarmScheduler.kt',
        ).readAsStringSync();
        expect(
          schedulerSource,
          contains('rousegrid_wakeup_audible_only_v4'),
        );
        expect(
          schedulerSource,
          contains('rousegrid_wakeup_audible_vibrate_sync_v5'),
        );
        expect(
          schedulerSource,
          contains('rousegrid_wakeup_vibrate_only_v4'),
        );
        expect(
          schedulerSource,
          contains('vibrationPattern = WAKEUP_VIBRATION_PATTERN'),
        );
        expect(
          schedulerSource,
          contains('emitInitialWakeupHardwareVibration(app)'),
        );
      },
    );

    testWidgets(
      'Selecting Audible + Vibration and triggering alarm displays live vibration pulse count and halts cleanly on STOP ALARM',
      (WidgetTester tester) async {
        final bridge = FakeVoicePlatformBridge();
        Completer<void>? holdChime;
        bridge.onPlayHook = () {
          holdChime = Completer<void>();
          return holdChime!.future;
        };
        bridge.onStopHook = () {
          if (holdChime != null && !holdChime!.isCompleted) {
            holdChime!.complete();
          }
        };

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

        final editAlarmBtn = find.byKey(const Key('pick_wake_up_time_button'));
        await tester.ensureVisible(editAlarmBtn);
        await tester.pumpAndSettle();
        await tester.tap(editAlarmBtn);
        await tester.pumpAndSettle();

        final audibleVibAlert = find.byKey(
          const Key('calendar_event_alert_notify_with_alarm_and_vibration'),
        );
        await tester.ensureVisible(audibleVibAlert);
        await tester.pumpAndSettle();
        await tester.tap(audibleVibAlert);
        await tester.pumpAndSettle();

        final saveBtn = find.byKey(const Key('calendar_event_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        expect(controller.alarmOutputMode, AlarmOutputMode.audibleAndVibration);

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

        expect(bridge.vibrationPulseCalls, 1);
        final modeReadout = tester
            .widget<Text>(find.byKey(const Key('active_alarm_output_mode_text')))
            .data;
        expect(modeReadout, contains('Mode: Audible + Vibration'));
        expect(modeReadout, contains('Vibration pulses: 1'));

        final stopBtn = find.byKey(const Key('stop_alarm_button'));
        await tester.ensureVisible(stopBtn);
        await tester.tap(stopBtn);
        await tester.pumpAndSettle();

        expect(bridge.stopVibrationCalls, greaterThanOrEqualTo(1));
        alarmController.dispose();
        controller.dispose();
      },
    );
  });
}
