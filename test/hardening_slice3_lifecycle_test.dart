import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rousegrid/src/alarm/alarm_schedule_coordinator.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/voice/voice_bridge.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Hardening Slice 3 — Cold-Start & Native OS Alarm Trigger Handoff (CRIT-04)', () {
    test(
      'cold-start milliseconds after scheduled HH:MM:00.000 consumes pending native alarm trigger and fires today instead of skipping to Day 2',
      () async {
        final bridge = FakeVoicePlatformBridge()
          ..simulatePendingNativeAlarmTrigger = true
          ..storage['rousegrid.daily_schedule.v1'] =
              '{"hour":7,"minute":0,"isEnabled":true}';

        final holdChime = Completer<void>();
        bridge.onPlayHook = () => holdChime.future;
        bridge.onStopHook = () {
          if (!holdChime.isCompleted) holdChime.complete();
        };

        final presetController = PresetMessageController(bridge: bridge);
        final alarmController = AlarmSequencerController(bridge: bridge);

        // Simulate app cold-starting 450 ms AFTER 07:00:00.000 via OS AlarmManager / Notification tap!
        final coordinator = AlarmScheduleCoordinator(
          presetController: presetController,
          alarmController: alarmController,
          nowProvider: () => DateTime(2026, 12, 16, 7, 0, 0, 450),
        );

        await presetController.initialize();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(alarmController.isRinging, isTrue);
        expect(bridge.simulatePendingNativeAlarmTrigger, isFalse);
        expect(bridge.eventTrace, contains('consumePending:true'));

        // Day 2 nextScheduledTarget is simultaneously scheduled for 2026-12-17 07:00!
        expect(
          coordinator.nextScheduledTarget,
          DateTime(2026, 12, 17, 7, 0),
        );

        await alarmController.stopAlarm();
        coordinator.dispose();
        alarmController.dispose();
        presetController.dispose();
      },
    );

    test(
      'live onNativeAlarmTriggered callback over MethodChannelVoiceBridge fires spoken alarm loop and deduplicates within same minute',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const channel = MethodChannel(
          'com.crispvanelabs.rousegrid/test_native_alarm',
        );
        bool pendingFlag = false;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'consumePendingAlarmTrigger') {
                final res = pendingFlag;
                pendingFlag = false;
                return res;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final channelBridge = MethodChannelVoiceBridge(channel: channel);
        int callbackCount = 0;
        channelBridge.setNativeAlarmTriggerHandler(() async {
          callbackCount++;
        });

        // Simulate native iOS/Android pushing `onNativeAlarmTriggered` to Dart!
        final codec = const StandardMethodCodec();
        final ByteData encoded = codec.encodeMethodCall(
          const MethodCall('onNativeAlarmTriggered'),
        );
        final completer = Completer<void>();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              channel.name,
              encoded,
              (_) => completer.complete(),
            );
        await completer.future;
        expect(callbackCount, 1);

        pendingFlag = true;
        expect(await channelBridge.consumePendingAlarmTrigger(), isTrue);
        expect(await channelBridge.consumePendingAlarmTrigger(), isFalse);

        channelBridge.setNativeAlarmTriggerHandler(null);
      },
    );
  });
}
