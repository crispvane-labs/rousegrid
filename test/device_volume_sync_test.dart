import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_screen.dart';
import 'package:rousegrid/src/voice/voice_bridge.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 2 of 14 — Phone Volume Button & Current Volume Level Sync', () {
    test('MethodChannelVoiceBridge multiplexes volume changes and native alarm triggers', () async {
      const channelName = 'com.crispvanelabs.rousegrid/test_volume_mux';
      const channel = MethodChannel(channelName);

      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getDeviceVolumeLevel') {
              return 0.64;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = MethodChannelVoiceBridge(channel: channel);
      expect(await bridge.getDeviceVolumeLevel(), closeTo(0.64, 0.001));

      final receivedVolumes = <double>[];
      int alarmTriggers = 0;

      bridge.setDeviceVolumeChangedHandler(receivedVolumes.add);
      bridge.setNativeAlarmTriggerHandler(() async {
        alarmTriggers++;
      });

      const codec = StandardMethodCodec();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channelName,
            codec.encodeMethodCall(
              const MethodCall('onDeviceVolumeChanged', 0.35),
            ),
            (_) {},
          );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channelName,
            codec.encodeMethodCall(
              const MethodCall('onNativeAlarmTriggered'),
            ),
            (_) {},
          );

      expect(receivedVolumes, [0.35]);
      expect(alarmTriggers, 1);

      // Removing native alarm handler keeps volume handler live.
      bridge.setNativeAlarmTriggerHandler(null);
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channelName,
            codec.encodeMethodCall(
              const MethodCall('onDeviceVolumeChanged', 0.85),
            ),
            (_) {},
          );
      expect(receivedVolumes, [0.35, 0.85]);
    });

    testWidgets(
      'Idle and active Wake-Up Alarm Audio Loop cards sync live with phone volume buttons and app resume',
      (tester) async {
        final bridge = FakeVoicePlatformBridge()
          ..simulatedDeviceVolumeLevel = 0.45;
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

        // 1. Initial current phone volume level (45%) is reflected on the idle loop card.
        expect(
          find.byKey(const Key('synced_device_volume_text')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Synced with phone volume (45%)'),
          findsOneWidget,
        );

        // 2. Pressing phone Volume Down to 0% updates idle readout immediately to muted warning.
        bridge.emitSimulatedVolumeChange(0.0);
        await tester.pump();
        expect(
          find.textContaining('0% — muted; press Volume Up'),
          findsOneWidget,
        );

        // 3. Changing phone volume outside app and resuming re-syncs automatically.
        bridge.simulatedDeviceVolumeLevel = 0.60;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Synced with phone volume (60%)'),
          findsOneWidget,
        );

        // 4. While alarm is ringing audibly, hardware volume button presses update active card live.
        unawaited(
          alarmController.triggerAlarm(
            presetMessage: controller.savedMessage,
            outputMode: AlarmOutputMode.audibleAndVibration,
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(
          find.byKey(const Key('active_alarm_synced_volume_text')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Audio volume: 60%'),
          findsOneWidget,
        );

        bridge.emitSimulatedVolumeChange(0.80);
        await tester.pump();
        expect(
          find.textContaining('Audio volume: 80%'),
          findsOneWidget,
        );

        await alarmController.stopAlarm();
        if (!playGate.isCompleted) {
          playGate.complete();
        }
        await tester.pumpAndSettle();
        alarmController.dispose();
        controller.dispose();
      },
    );

    testWidgets(
      'Vibration Only (0 dB) mode hides active audio volume readout while ringing',
      (tester) async {
        final bridge = FakeVoicePlatformBridge()
          ..simulatedDeviceVolumeLevel = 0.50;
        final hold = Completer<void>();
        final controller = PresetMessageController(bridge: bridge);
        await controller.initialize();
        final vibAlarm = AlarmSequencerController(
          bridge: bridge,
          pauseScheduler: (_, cancel) => Future.any([hold.future, cancel]),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: PresetMessageScreen(
              controller: controller,
              alarmController: vibAlarm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        unawaited(
          vibAlarm.triggerAlarm(
            presetMessage: controller.savedMessage,
            outputMode: AlarmOutputMode.vibrationOnly,
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(
          find.byKey(const Key('active_alarm_ringing_card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('active_alarm_synced_volume_text')),
          findsNothing,
        );

        await vibAlarm.stopAlarm();
        if (!hold.isCompleted) {
          hold.complete();
        }
        await tester.pumpAndSettle();
        vibAlarm.dispose();
        controller.dispose();
      },
    );
  });
}
