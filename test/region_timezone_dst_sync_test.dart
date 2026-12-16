import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/device_timezone_info.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/voice/voice_bridge.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 10 of 14 — Diemleaf Region, Time Zone & Daylight Saving Sync', () {
    test('formats Diemleaf DST active, Standard Time auto-adjust, and fixed-offset descriptions accurately', () {
      const dstActive = DeviceTimeZoneInfo(
        zoneId: 'Australia/Melbourne',
        abbreviation: 'AEDT',
        utcOffsetMinutes: 660,
        isDaylightSaving: true,
        observesDaylightSaving: true,
      );
      expect(
        dstActive.dstStatusLabel,
        'Daylight Saving Time active (auto-adjusted)',
      );
      expect(
        dstActive.diemleafZoneDescription,
        'Australia/Melbourne (UTC+11:00 • Daylight Saving Time)',
      );
      expect(
        dstActive.diemleafSyncSummary,
        contains('Device Clock Zone: Australia/Melbourne (UTC+11:00)'),
      );
      expect(
        dstActive.diemleafSyncSummary,
        contains('Status: Daylight Saving Time active (auto-adjusted)'),
      );

      const standardVariable = DeviceTimeZoneInfo(
        zoneId: 'Australia/Melbourne',
        abbreviation: 'AEST',
        utcOffsetMinutes: 600,
        isDaylightSaving: false,
        observesDaylightSaving: true,
      );
      expect(
        standardVariable.dstStatusLabel,
        'Standard Time active (auto-adjusts on DST change)',
      );
      expect(
        standardVariable.diemleafZoneDescription,
        'Australia/Melbourne (UTC+10:00 • Standard Time)',
      );

      const fixedOffset = DeviceTimeZoneInfo(
        zoneId: 'Asia/Tokyo',
        abbreviation: 'JST',
        utcOffsetMinutes: 540,
        isDaylightSaving: false,
        observesDaylightSaving: false,
      );
      expect(
        fixedOffset.dstStatusLabel,
        'Standard Time (fixed UTC offset — no DST transitions)',
      );
      expect(fixedOffset.diemleafZoneDescription, 'Asia/Tokyo (UTC+09:00)');
    });

    test('live onDeviceTimeZoneChanged over MethodChannelVoiceBridge resyncs armed native alarm automatically', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('com.crispvanelabs.rousegrid/test_tz_sync');
      int scheduleCount = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            switch (call.method) {
              case 'loadString':
              case 'loadSecret':
                return null;
              case 'saveString':
              case 'saveSecret':
                return null;
              case 'hasCachedWav':
                return false;
              case 'getDeviceVolumeLevel':
                return 0.8;
              case 'getDeviceTimeZoneInfo':
                return <String, dynamic>{
                  'zoneId': 'Australia/Melbourne',
                  'abbreviation': 'AEDT',
                  'utcOffsetMinutes': 660,
                  'isDaylightSaving': true,
                  'observesDaylightSaving': true,
                };
              case 'scheduleNativeDailyAlarm':
                scheduleCount++;
                return <String, dynamic>{
                  'osScheduled': true,
                  'permissionDenied': false,
                };
              case 'consumePendingAlarmTrigger':
                return false;
              default:
                return null;
            }
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = MethodChannelVoiceBridge(channel: channel);
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();
      await controller.updateDailyAlarmSchedule(
        hour: 7,
        minute: 0,
        isEnabled: true,
      );
      expect(scheduleCount, 1);
      expect(controller.deviceTimeZoneInfo.isDaylightSaving, isTrue);

      // Simulate Android ACTION_TIMEZONE_CHANGED / iOS NSSystemTimeZoneDidChange broadcast
      // when crossing out of DST into Standard Time (`UTC+11:00` -> `UTC+10:00`).
      final ByteData message = const StandardMethodCodec().encodeMethodCall(
        const MethodCall('onDeviceTimeZoneChanged', <String, dynamic>{
          'zoneId': 'Australia/Melbourne',
          'abbreviation': 'AEST',
          'utcOffsetMinutes': 600,
          'isDaylightSaving': false,
          'observesDaylightSaving': true,
        }),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(channel.name, message, (_) {});
      await Future<void>.delayed(Duration.zero);

      expect(controller.deviceTimeZoneInfo.abbreviation, 'AEST');
      expect(controller.deviceTimeZoneInfo.utcOffsetMinutes, 600);
      expect(controller.deviceTimeZoneInfo.isDaylightSaving, isFalse);
      // Armed OS daily alarm was automatically rescheduled for the new DST offset!
      expect(scheduleCount, 2);

      controller.dispose();
    });

    testWidgets(
      'displays live DST sync status in Daily Wake-Up Alarm, opens Diemleaf sync dialog, and resyncs on Sync Now',
      (WidgetTester tester) async {
        final bridge = FakeVoicePlatformBridge()
          ..simulatedTimeZoneInfo = const DeviceTimeZoneInfo(
            zoneId: 'Australia/Melbourne',
            abbreviation: 'AEDT',
            utcOffsetMinutes: 660,
            isDaylightSaving: true,
            observesDaylightSaving: true,
          );
        final controller = PresetMessageController(bridge: bridge);
        await controller.initialize();
        await controller.updateDailyAlarmSchedule(
          hour: 6,
          minute: 45,
          isEnabled: true,
        );
        final baselineScheduleCalls = bridge.scheduleNativeCalls;

        await tester.pumpWidget(RousegridApp(controller: controller));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Region, Time Zone & Daylight Saving Sync: '
            'Daylight Saving Time active (auto-adjusted)',
          ),
          findsOneWidget,
        );

        // Tap the timezone badge next to the alarm time to open the Diemleaf sync dialog.
        final badgeFinder = find.byKey(const Key('scheduled_timezone_badge'));
        await tester.ensureVisible(badgeFinder);
        await tester.tap(badgeFinder);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('region_timezone_dst_sync_dialog')),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Device Clock Zone: Australia/Melbourne (UTC+11:00)',
          ),
          findsOneWidget,
        );

        // Emit a live OS timezone broadcast while the dialog is open (`Asia/Tokyo`).
        bridge.emitSimulatedTimeZoneChange(
          const DeviceTimeZoneInfo(
            zoneId: 'Asia/Tokyo',
            abbreviation: 'JST',
            utcOffsetMinutes: 540,
            isDaylightSaving: false,
            observesDaylightSaving: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Device Clock Zone: Asia/Tokyo (UTC+09:00)'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Status: Standard Time (fixed UTC offset — no DST transitions)',
          ),
          findsOneWidget,
        );
        expect(
          bridge.scheduleNativeCalls,
          greaterThan(baselineScheduleCalls),
        );

        // Tap >= 48 dp Sync Now button and confirm manual resync succeeds cleanly.
        final syncNowBtn = find.byKey(
          const Key('sync_timezone_dst_now_button'),
        );
        expect(tester.getSize(syncNowBtn).height, greaterThanOrEqualTo(48));
        final beforeManualSyncCalls = bridge.scheduleNativeCalls;
        await tester.tap(syncNowBtn);
        await tester.pumpAndSettle();
        expect(bridge.scheduleNativeCalls, beforeManualSyncCalls + 1);

        await tester.tap(
          find.byKey(const Key('close_timezone_dst_dialog_button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Synced Region, Time Zone & Daylight Saving: Asia/Tokyo (UTC+09:00).',
          ),
          findsOneWidget,
        );

        // Disarm alarm before exiting test so no periodic timers remain pending.
        expect(
          find.byKey(const Key('daily_alarm_enable_switch')),
          findsNothing,
        );
        await controller.updateDailyAlarmSchedule(isEnabled: false);
        await tester.pumpAndSettle();
      },
    );
  });
}
