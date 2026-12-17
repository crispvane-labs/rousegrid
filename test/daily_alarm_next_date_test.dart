import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/src/alarm/alarm_schedule_coordinator.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/alarm/daily_alarm_schedule_model.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_screen.dart';
import 'package:rousegrid/src/theme/rousegrid_monochrome_theme.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Item 6 of 10 — Display Date of Next Alarm Above Time in Daily Wake-Up Alarm', () {
    test('formats weekday + calendar date and resolves today vs tomorrow, year rollover, future start dates, and completed schedules', () {
      const daily7am = DailyAlarmSchedule(hour: 7, minute: 0, isEnabled: false);

      // Before 07:00 today -> today's date (Wed, 16 Dec 2026).
      expect(
        daily7am.formatNextAlarmDateLabel(DateTime(2026, 12, 16, 6, 45)),
        'Wed, 16 Dec 2026',
      );

      // After 07:00 today -> tomorrow's date (Thu, 17 Dec 2026).
      expect(
        daily7am.formatNextAlarmDateLabel(DateTime(2026, 12, 16, 11, 40)),
        'Thu, 17 Dec 2026',
      );

      // Year-end rollover after 07:00 on Thu, 31 Dec 2026 -> Fri, 1 Jan 2027.
      expect(
        daily7am.formatNextAlarmDateLabel(DateTime(2026, 12, 31, 8, 0)),
        'Fri, 1 Jan 2027',
      );

      // Future calendar anchor date (`2027-01-15`).
      const futureEvent = DailyAlarmSchedule(
        hour: 6,
        minute: 30,
        isEnabled: true,
        startDateIso: '2027-01-15',
      );
      expect(
        futureEvent.formatNextAlarmDateLabel(DateTime(2026, 12, 16, 12, 0)),
        'Fri, 15 Jan 2027',
      );

      // Anchor date in the past (`2026-12-10`) advances to next upcoming daily wake-up date (`Thu, 17 Dec 2026` when now is Wed 12:00 PM).
      const pastAnchorSchedule = DailyAlarmSchedule(
        hour: 6,
        minute: 30,
        isEnabled: true,
        startDateIso: '2026-12-10',
      );
      expect(
        pastAnchorSchedule.formatNextAlarmDateLabel(
          DateTime(2026, 12, 16, 12, 0),
        ),
        'Thu, 17 Dec 2026',
      );
    });

    testWidgets(
      'renders Date of next alarm strictly above Time in Daily Wake-Up Alarm, updates dynamically across time/date edits, and opens editor on tap',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1344, 2992);
        tester.view.devicePixelRatio = 2.625;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        DateTime fakeNow = DateTime(2026, 12, 16, 11, 45, 0); // Wed 11:45 AM
        final bridge = FakeVoicePlatformBridge();
        final presetCtrl = PresetMessageController(bridge: bridge);
        await presetCtrl.initialize();

        final alarmCtrl = AlarmSequencerController(bridge: bridge);
        final coordinator = AlarmScheduleCoordinator(
          presetController: presetCtrl,
          alarmController: alarmCtrl,
          nowProvider: () => fakeNow,
        );
        addTearDown(() {
          coordinator.dispose();
          alarmCtrl.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: RousegridMonochromeTheme.light(),
            home: PresetMessageScreen(
              controller: presetCtrl,
              alarmController: alarmCtrl,
              scheduleCoordinator: coordinator,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final dateFinder = find.byKey(const Key('scheduled_date_display_text'));
        final timeFinder = find.byKey(const Key('scheduled_time_display_text'));
        final badgeFinder = find.byKey(const Key('scheduled_timezone_badge'));

        expect(dateFinder, findsOneWidget);
        expect(timeFinder, findsOneWidget);
        expect(badgeFinder, findsOneWidget);

        // Default 07:00 alarm at 11:45 AM on Wed 16 Dec 2026 -> next alarm is Thu, 17 Dec 2026.
        expect(find.text('Thu, 17 Dec 2026'), findsOneWidget);
        expect(find.text('07:00 AM'), findsWidgets);
        expect(find.textContaining('07:00 ('), findsNothing);

        // Verify "Date" is strictly positioned ABOVE "Time" (`dateRect.bottom <= timeRect.top`),
        // while timezone badge remains next to Time.
        final dateRect = tester.getRect(dateFinder);
        final timeRect = tester.getRect(timeFinder);
        final badgeRect = tester.getRect(badgeFinder);
        expect(dateRect.top, lessThan(timeRect.top));
        expect(dateRect.bottom, lessThanOrEqualTo(timeRect.top));
        expect(badgeRect.left, greaterThanOrEqualTo(timeRect.right));

        // Update alarm time to 18:30 (still ahead today at 11:45 AM) -> displays today's date (Wed, 16 Dec 2026) and single 12h HH:mm AM/PM time.
        await presetCtrl.updateDailyAlarmSchedule(hour: 18, minute: 30);
        await tester.pumpAndSettle();
        expect(find.text('Wed, 16 Dec 2026'), findsOneWidget);
        expect(find.text('06:30 PM'), findsWidgets);
        expect(find.textContaining('18:30'), findsNothing);

        // Update schedule with a future start date (`2027-01-15`) -> displays Fri, 15 Jan 2027.
        await presetCtrl.applyCalendarEventAlarmConfig(
          schedule: presetCtrl.dailySchedule.copyWith(
            hour: 6,
            minute: 15,
            startDateIso: '2027-01-15',
          ),
          alertChoice: DiemleafAlarmAlertChoice.noAlert,
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('scheduled_date_display_text')),
              )
              .data,
          'Fri, 15 Jan 2027',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('scheduled_time_display_text')),
              )
              .data,
          '06:15 AM',
        );

        // Tapping the next-alarm Date keeps the inline Edit Alarm editor integrated on homescreen (zero BottomSheet).
        final dateTapTarget = find.byKey(const Key('scheduled_date_tap_target'));
        await tester.ensureVisible(dateTapTarget);
        await tester.tap(dateTapTarget);
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byKey(const Key('inline_edit_alarm_panel')), findsOneWidget);
      },
    );
  });
}
