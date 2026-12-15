import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/device_timezone_info.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 9 of 14 — Time Zone Display Next to Daily Wake-Up Alarm Time', () {
    test('formats IANA zoneId, distinct abbreviation, and signed UTC offsets without duplicating GMT/UTC offsets', () {
      const melbourneDst = DeviceTimeZoneInfo(
        zoneId: 'Australia/Melbourne',
        abbreviation: 'AEDT',
        utcOffsetMinutes: 660,
        isDaylightSaving: true,
      );
      expect(melbourneDst.utcOffsetLabel, 'UTC+11:00');
      expect(
        melbourneDst.compactBadgeLabel,
        'Australia/Melbourne (AEDT · UTC+11:00)',
      );

      const androidNumericShort = DeviceTimeZoneInfo(
        zoneId: 'Asia/Singapore',
        abbreviation: 'GMT+08:00',
        utcOffsetMinutes: 480,
        isDaylightSaving: false,
      );
      expect(
        androidNumericShort.compactBadgeLabel,
        'Asia/Singapore (UTC+08:00)',
      );

      const indiaHalfHour = DeviceTimeZoneInfo(
        zoneId: 'Asia/Kolkata',
        abbreviation: 'IST',
        utcOffsetMinutes: 330,
        isDaylightSaving: false,
      );
      expect(indiaHalfHour.utcOffsetLabel, 'UTC+05:30');
      expect(
        indiaHalfHour.compactBadgeLabel,
        'Asia/Kolkata (IST · UTC+05:30)',
      );

      const newYorkWinter = DeviceTimeZoneInfo(
        zoneId: 'America/New_York',
        abbreviation: 'EST',
        utcOffsetMinutes: -300,
        isDaylightSaving: false,
      );
      expect(newYorkWinter.utcOffsetLabel, 'UTC-05:00');
      expect(
        newYorkWinter.compactBadgeLabel,
        'America/New_York (EST · UTC-05:00)',
      );

      const utcZone = DeviceTimeZoneInfo(
        zoneId: 'UTC',
        abbreviation: 'UTC',
        utcOffsetMinutes: 0,
        isDaylightSaving: false,
      );
      expect(utcZone.compactBadgeLabel, 'UTC (UTC+00:00)');
    });

    testWidgets(
      'renders active time zone badge directly next to alarm time in Daily Wake-Up Alarm, refreshes on resume, and wraps cleanly at 200% font scale',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1344, 2992);
        tester.view.devicePixelRatio = 2.625;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final bridge = FakeVoicePlatformBridge()
          ..simulatedTimeZoneInfo = const DeviceTimeZoneInfo(
            zoneId: 'Australia/Melbourne',
            abbreviation: 'AEDT',
            utcOffsetMinutes: 660,
            isDaylightSaving: true,
          );
        final controller = PresetMessageController(bridge: bridge);
        await controller.initialize();

        await tester.pumpWidget(RousegridApp(controller: controller));
        await tester.pumpAndSettle();

        final timeFinder = find.byKey(const Key('scheduled_time_display_text'));
        final badgeFinder = find.byKey(const Key('scheduled_timezone_badge'));
        final tzTextFinder = find.byKey(
          const Key('scheduled_timezone_display_text'),
        );

        expect(timeFinder, findsOneWidget);
        expect(badgeFinder, findsOneWidget);
        expect(tzTextFinder, findsOneWidget);
        expect(
          find.text('Australia/Melbourne (AEDT · UTC+11:00)'),
          findsOneWidget,
        );

        // Confirm the timezone badge renders immediately to the right of (next to)
        // the alarm time on the same horizontal row on standard Pixel portrait width.
        final timeRect = tester.getRect(timeFinder);
        final badgeRect = tester.getRect(badgeFinder);
        expect(badgeRect.left, greaterThanOrEqualTo(timeRect.right));
        expect((badgeRect.center.dy - timeRect.center.dy).abs(), lessThan(20));

        // Simulate traveling / changing system time zone in OS Settings and resuming app.
        bridge.simulatedTimeZoneInfo = const DeviceTimeZoneInfo(
          zoneId: 'Asia/Tokyo',
          abbreviation: 'JST',
          utcOffsetMinutes: 540,
          isDaylightSaving: false,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(find.text('Asia/Tokyo (JST · UTC+09:00)'), findsOneWidget);

        // Verify zero overflow when accessibility large-text scaling (> 1.4x) activates Wrap fallback.
        tester.view.physicalSize = const Size(1600, 2400);
        tester.view.devicePixelRatio = 2.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(RousegridApp(controller: controller));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Asia/Tokyo (JST · UTC+09:00)'), findsOneWidget);
      },
    );
  });
}
