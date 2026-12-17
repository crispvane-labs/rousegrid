import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/features/settings/rousegrid_settings_catalog.dart';
import 'package:rousegrid/src/interop/rousegrid_portability_codec.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Feature 14: Diemleaf Settings Catalog & Alphabetical Ordering', () {
    test(
      'includes all requested Diemleaf settings personalized to Rousegrid in strict A-Z order',
      () {
        final sections = RousegridSettingsCatalog.alphabeticalSections;
        final titles = sections.map((s) => s.title).toList();

        expect(
          titles,
          equals(<String>[
            'About',
            'Alarm & Notification Health',
            'How To',
            'Legal & Licenses',
            'Light or Dark mode',
            'Markdown Notes Folder & Live Sync',
            'Max Alert Time Limit',
            'Offline Data Portability',
            'Optional: Custom Text Studio Neural Voice (Kore) Pre-Cache',
            'Privacy & Security',
            'Region, Time Zone & Daylight Saving Sync',
            'Report a Concern',
            'Search Operator & Command Reference',
            'Shortcut Keys',
            'Zero-PII Local-First Privacy',
          ]),
        );

        final sortedCheck = List<String>.from(titles)
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        expect(titles, equals(sortedCheck));

        // Nested How To guides & Search Operator categories are also strictly A-Z.
        final howToTitles = RousegridSettingsCatalog.alphabeticalHowToGuides
            .map((g) => g.title)
            .toList();
        final sortedHowTo = List<String>.from(howToTitles)
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        expect(howToTitles, equals(sortedHowTo));

        final opTitles = RousegridSettingsCatalog.alphabeticalOperatorCategories
            .map((c) => c.title)
            .toList();
        expect(
          opTitles,
          equals(<String>[
            'Core Boolean',
            'Scoped Fields',
            'Tags & Triage',
            'Wildcard & Proximity',
          ]),
        );

        // Enforce crispvanelabs.com domain exclusivity (never curatedtech.au).
        for (final section in sections) {
          expect(section.body.contains('curatedtech.au'), isFalse);
        }
        expect(
          RousegridSettingsCatalog.docsUrl,
          startsWith('https://crispvanelabs.com/'),
        );
        expect(
          RousegridSettingsCatalog.privacyUrl,
          startsWith('https://crispvanelabs.com/'),
        );
        expect(
          RousegridSettingsCatalog.supportUrl,
          startsWith('https://crispvanelabs.com/'),
        );
      },
    );

    test(
      'Offline Data Portability round-trips presets, schedule, limit, and mode with zero API-key leakage',
      () async {
        final sourceBridge = FakeVoicePlatformBridge();
        final sourceCtrl = PresetMessageController(bridge: sourceBridge);
        await sourceCtrl.initialize();

        await sourceCtrl.setUserApiKey('AIza_NEVER_EXPORT_SECRET_KEY');
        sourceCtrl.updateDraftMessageAt(
          0,
          'Do NOT drink coffee first thing — drink warm water. #morning',
        );
        sourceCtrl.addPresetMessageAfter(
          0,
          initialText: '刚醒来头脑迷糊，先喝一杯温水，不要喝咖啡。',
        );
        await sourceCtrl.savePresetMessage();
        await sourceCtrl.setMaxAlertMinutes(42);
        await sourceCtrl.setAlarmOutputMode(
          AlarmOutputMode.audibleAndVibration,
        );
        await sourceCtrl.setThemeModeName('dark');
        await sourceCtrl.updateDailyAlarmSchedule(
          hour: 6,
          minute: 35,
          isEnabled: true,
        );

        final exportSummary = await sourceCtrl.exportOfflineBackup();
        expect(exportSummary, contains('2 preset messages'));
        expect(sourceBridge.exportBackupCalls, 1);
        final exportedJson = sourceBridge.lastExportedBackupJson!;
        expect(exportedJson.contains('AIza_NEVER_EXPORT_SECRET_KEY'), isFalse);

        final decodedMap = jsonDecode(exportedJson) as Map<String, dynamic>;
        expect(decodedMap['app'], 'Rousegrid');
        expect(decodedMap['zeroPii'], isTrue);

        // Restore into a fresh controller via importOfflineBackup.
        final targetBridge = FakeVoicePlatformBridge()
          ..nextSimulatedImportBackupPayload = exportedJson;
        final targetCtrl = PresetMessageController(bridge: targetBridge);
        await targetCtrl.initialize();

        final importSummary = await targetCtrl.importOfflineBackup();
        expect(importSummary, contains('Imported 2 preset messages'));
        expect(targetCtrl.savedMessages.length, 2);
        expect(targetCtrl.savedMessages[1], contains('刚醒来头脑迷糊'));
        expect(targetCtrl.maxAlertMinutes, 42);
        expect(targetCtrl.alarmOutputMode, AlarmOutputMode.audibleAndVibration);
        expect(targetCtrl.themeModeName, 'dark');
        expect(targetCtrl.dailySchedule.hour, 6);
        expect(targetCtrl.dailySchedule.minute, 35);
        expect(targetCtrl.dailySchedule.isEnabled, isTrue);
        expect(targetCtrl.userApiKey, isEmpty);
      },
    );

    test(
      'RousegridPortabilityCodec rejects oversized (>2 MB) payloads and accepts direct Markdown files',
      () {
        final oversized = 'a' * (RousegridPortabilityCodec.maxImportBytes + 16);
        expect(
          () => RousegridPortabilityCodec.decodeImportPayload(oversized),
          throwsA(isA<FormatException>()),
        );

        final mdSnapshot = RousegridPortabilityCodec.decodeImportPayload(
          '# Rousegrid_Alarm_Preset_Spoken_Reminder_Message\n\n'
          '- Drink water before touching the kettle.\n'
          '- Open the blinds for 2 minutes of daylight.\n',
        );
        expect(mdSnapshot.presetMessages, <String>[
          'Drink water before touching the kettle.',
          'Open the blinds for 2 minutes of daylight.',
        ]);
      },
    );
  });

  testWidgets(
    'Feature 14 UI: single Settings button opens Diemleaf Settings with interactive Health, How To, Portability, and Reference sections',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge()
        ..nextSimulatedImportBackupPayload = jsonEncode(<String, dynamic>{
          'schemaVersion': 1,
          'presetMessages': <String>[
            'Hydrate with 300 ml water before any coffee.',
          ],
          'maxAlertMinutes': 25,
          'alarmOutputMode': 'vibration_only',
          'themeMode': 'dark',
        });
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      await tester.pumpWidget(RousegridApp(controller: controller));
      await tester.pumpAndSettle();

      // Only one unified Settings button exists in the AppBar (no separate Help button).
      expect(find.text('Help'), findsNothing);
      expect(find.byKey(const Key('menu_bar_settings_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('rousegrid_unified_settings_screen')),
        findsOneWidget,
      );
      final settingsScrollable = find.descendant(
        of: find.byKey(const Key('rousegrid_unified_settings_screen')),
        matching: find.byType(Scrollable),
      );

      Future<void> scrollAndTap(Finder target) async {
        await tester.scrollUntilVisible(
          target,
          140,
          scrollable: settingsScrollable,
        );
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      // Expand Alarm & Notification Health and trigger Open Alarm Permission Settings.
      await scrollAndTap(
        find.byKey(
          const Key('settings_section_button_alarm_and_notification_health'),
        ),
      );
      expect(
        find.byKey(const Key('settings_alarm_permission_health_text')),
        findsOneWidget,
      );
      await scrollAndTap(
        find.byKey(const Key('settings_open_alarm_permissions_button')),
      );
      expect(bridge.openPermissionSettingsCalls, 1);

      // Expand How To and open the first alphabetical nested guide.
      await scrollAndTap(
        find.byKey(const Key('settings_section_button_how_to')),
      );
      await scrollAndTap(
        find.byKey(
          const Key('howto_guide_button_alternating_chime_and_spoken_loop'),
        ),
      );
      expect(
        find.byKey(
          const Key('howto_guide_body_alternating_chime_and_spoken_loop'),
        ),
        findsOneWidget,
      );

      // Expand Offline Data Portability and trigger Export + Import.
      await scrollAndTap(
        find.byKey(
          const Key('settings_section_button_offline_data_portability'),
        ),
      );
      await scrollAndTap(
        find.byKey(const Key('settings_export_backup_button')),
      );
      expect(bridge.exportBackupCalls, 1);

      await scrollAndTap(
        find.byKey(const Key('settings_import_backup_button')),
      );
      expect(bridge.importBackupCalls, 1);
      expect(
        controller.savedMessages.single,
        'Hydrate with 300 ml water before any coffee.',
      );
      expect(controller.maxAlertMinutes, 25);
      expect(controller.alarmOutputMode, AlarmOutputMode.vibrationOnly);
      expect(controller.themeModeName, 'dark');

      // Expand Search Operator & Command Reference and open Core Boolean.
      await scrollAndTap(
        find.byKey(
          const Key(
            'settings_section_button_search_operator_and_command_reference',
          ),
        ),
      );
      await scrollAndTap(
        find.byKey(const Key('operator_category_button_core_boolean')),
      );
      expect(
        find.byKey(const Key('operator_category_body_core_boolean')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('close_settings_screen_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('rousegrid_unified_settings_screen')),
        findsNothing,
      );
    },
  );
}
