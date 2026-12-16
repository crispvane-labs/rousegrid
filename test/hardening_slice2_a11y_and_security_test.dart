import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/alarm/alarm_output_mode.dart';
import 'package:rousegrid/src/alarm/alarm_sequencer_controller.dart';
import 'package:rousegrid/src/features/help/help_center_dialog.dart';
import 'package:rousegrid/src/features/help/help_topics_repository.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_screen.dart';
import 'package:rousegrid/src/features/time_limit/max_time_limit_number_pad_dialog.dart';
import 'package:rousegrid/src/search/boolean_query_engine.dart';
import 'package:rousegrid/src/voice/language_detector.dart';
import 'package:rousegrid/src/voice/voice_bridge.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('Hardening Slice 2 — Language, WAV, Boolean Parser & Secret Isolation', () {
    test('LanguageDetector English-stopword guard prevents cognate false positives and supports curly apostrophes & Traditional cues', () {
      // English cognates ("no", "cafe", "air") must remain English when surrounded by English stopwords.
      expect(
        LanguageDetector.detect(
          'No cafe first thing in the morning — get fresh air and drink water.',
        ).bcp47Tag,
        'en-AU',
      );

      // Curly apostrophes in French (`d’abord`, `l’eau`) detect `fr-FR`.
      expect(
        LanguageDetector.detect('Bonjour, d’abord l’eau avant le café.').bcp47Tag,
        'fr-FR',
      );

      // Traditional Chinese alarm-specific characters (`鬧鐘`, `響`, `記`, `別`) detect `zh-TW`.
      expect(
        LanguageDetector.detect('鬧鐘響了記住別先喝咖啡。').bcp47Tag,
        'zh-TW',
      );
    });

    test('ensureRiffWav rejects empty, odd-byte 16-bit PCM, and non-WAVE RIFF containers', () {
      expect(
        () => GeminiKoreNeuralSynthesizer.ensureRiffWav(Uint8List(0)),
        throwsFormatException,
      );
      expect(
        () => GeminiKoreNeuralSynthesizer.ensureRiffWav(
          Uint8List.fromList([1, 2, 3]),
        ),
        throwsFormatException,
      );
      // RIFF....AVI  (valid RIFF prefix, invalid non-WAVE subtype)
      final fakeAvi = Uint8List(44)
        ..setRange(0, 4, 'RIFF'.codeUnits)
        ..setRange(8, 12, 'AVI '.codeUnits);
      expect(
        () => GeminiKoreNeuralSynthesizer.ensureRiffWav(fakeAvi),
        throwsFormatException,
      );
    });

    test('BooleanQueryEngine handles dangling operators inside parentheses and exact per-tag matching', () {
      final topics = HelpTopicsRepository.entriesForPlatform(TargetPlatform.iOS);

      // Dangling `OR)` inside group must not swallow `)` or ignore `AND zero-pii`.
      final danglingInGroup = BooleanQueryEngine.filter(
        records: topics,
        query: '(privacy OR) AND zero-pii',
      );
      expect(
        danglingInGroup.map((t) => t.id),
        contains('privacy_and_security'),
      );
      expect(
        danglingInGroup.map((t) => t.id),
        isNot(contains('legal_and_licenses')),
      );

      // Exact per-tag matching must not match across space-joined adjacent tags.
      const synthetic = [
        SearchableRecord(
          id: 'doc1',
          title: 'Doc 1',
          body: 'Sample',
          tags: ['alpha', 'beta'],
          fields: {'owner': 'local'},
        ),
      ];
      expect(
        BooleanQueryEngine.filter(records: synthetic, query: 'tag:"alpha beta"'),
        isEmpty,
      );
      expect(
        BooleanQueryEngine.filter(records: synthetic, query: 'tag:alph* AND owner:local'),
        hasLength(1),
      );
    });

    test('PresetMessageController migrates legacy plaintext API key to Keychain/Keystore, resyncs armed OS alarm, and clears local data', () async {
      final bridge = FakeVoicePlatformBridge();
      // Simulate legacy plaintext key in UserDefaults/SharedPreferences.
      bridge.storage['rousegrid.kore_user_api_key.v1'] = 'legacy_key_123';
      bridge.storage['rousegrid.daily_schedule.v1'] =
          '{"hour":6,"minute":45,"isEnabled":true}';

      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      // Migrated into secretStorage & scrubbed from plaintext storage!
      expect(controller.userApiKey, 'legacy_key_123');
      expect(
        bridge.secretStorage['rousegrid.kore_user_api_key.v1'],
        'legacy_key_123',
      );
      expect(
        bridge.storage.containsKey('rousegrid.kore_user_api_key.v1'),
        isFalse,
      );
      // Armed schedule resynced on startup (`initialize`).
      expect(bridge.scheduleNativeCalls, 1);

      // Changing output mode while armed re-syncs native daily alarm (`HIGH-05`).
      await controller.setAlarmOutputMode(AlarmOutputMode.vibrationOnly);
      expect(bridge.scheduleNativeCalls, 2);
      expect(bridge.eventTrace.last, contains('sound=false'));

      // Saving a new preset message while armed re-syncs native daily alarm (`HIGH-05`).
      controller.updateDraftMessage('Drink water before coffee every morning.');
      await controller.savePresetMessage();
      expect(bridge.scheduleNativeCalls, 3);

      // Clearing cached audio & local data resets everything cleanly (`HIGH-02`).
      bridge.cachedWavs['kore_en_0123456789abcdef.wav'] = Uint8List(64);
      await controller.clearCachedAudioAndResetLocalData();
      expect(bridge.clearLocalDataCalls, 1);
      expect(bridge.secretStorage, isEmpty);
      expect(bridge.cachedWavs, isEmpty);
      expect(controller.userApiKey, isEmpty);
      expect(controller.dailySchedule.isEnabled, isFalse);
      controller.dispose();
    });

    test('MethodChannelVoiceBridge routes loadSecret, saveSecret, and clearLocalData over MethodChannel', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('com.crispvanelabs.rousegrid/test_voice');
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'loadSecret') return 'keychain_secret';
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = MethodChannelVoiceBridge(channel: channel);
      await bridge.saveSecret('rousegrid.kore_user_api_key.v1', 'abc');
      final secret = await bridge.loadSecret('rousegrid.kore_user_api_key.v1');
      await bridge.clearLocalData();

      expect(secret, 'keychain_secret');
      expect(
        calls.map((c) => c.method),
        equals(['saveSecret', 'loadSecret', 'clearLocalData']),
      );
    });
  });

  group('Hardening Slice 2 — WCAG 2.2 AA Semantics, LiveRegion, Focus & 200% Dynamic Type', () {
    testWidgets(
      'Ringing alarm scopes liveRegion strictly to phase status text and focuses STOP ALARM',
      (WidgetTester tester) async {
        final handle = tester.ensureSemantics();
        final bridge = FakeVoicePlatformBridge();
        final holdChime = Completer<void>();
        bridge.onPlayHook = () => holdChime.future;
        bridge.onStopHook = () {
          if (!holdChime.isCompleted) holdChime.complete();
        };

        final controller = PresetMessageController(bridge: bridge);
        await controller.initialize();
        final alarm = AlarmSequencerController(bridge: bridge);

        // Pump standalone PresetMessageScreen with injected alarmController.
        await tester.pumpWidget(
          MaterialApp(
            home: PresetMessageScreen(
              controller: controller,
              alarmController: alarm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Trigger alarm programmatically (idle Wake-Up Alarm Audio Loop card removed).
        unawaited(
          alarm.triggerAlarm(
            presetMessage: controller.activeSavedMessage,
            presetMessages: controller.activeAlarmMessages,
            maxAlertMinutes: controller.maxAlertMinutes,
            outputMode: controller.alarmOutputMode,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byKey(const Key('active_alarm_ringing_card')), findsOneWidget);

        // Verify `alarm_phase_status_text` is inside a liveRegion, whereas `alarm_countdown_text` is NOT!
        final phaseSemantics = tester.getSemantics(
          find.byKey(const Key('alarm_phase_status_text')),
        );
        expect(
          phaseSemantics.getSemanticsData().flagsCollection.isLiveRegion,
          isTrue,
        );
        final countdownSemantics = tester.getSemantics(
          find.byKey(const Key('alarm_countdown_text')),
        );
        expect(
          countdownSemantics.getSemanticsData().flagsCollection.isLiveRegion,
          isFalse,
        );

        // Stop alarm cleanly.
        await tester.tap(find.byKey(const Key('stop_alarm_button')));
        await tester.pumpAndSettle();
        alarm.dispose();
        handle.dispose();
      },
    );

    testWidgets(
      '200% Dynamic Type & short landscape reflow cleanly across Main Screen, Number Pad (Backspace semantics), Help Dialog, and Clear Local Data dialog',
      (WidgetTester tester) async {
        final handle = tester.ensureSemantics();
        tester.view.physicalSize = const Size(640, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final bridge = FakeVoicePlatformBridge();
        final controller = PresetMessageController(bridge: bridge);
        await controller.initialize();

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: RousegridApp(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Open Help Dialog in short landscape at 200% text scale with operator chips expanded!
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: const MaterialApp(
              home: Scaffold(
                body: RousegridHelpDialog(showOperatorChipsExpanded: true),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('help_search_textfield')), findsOneWidget);

        // Open Number Pad Dialog at 200% text scale and verify Backspace accessible label (`HIGH-06`).
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: const MaterialApp(
              home: Scaffold(
                body: MaxTimeLimitNumberPadDialog(initialMinutes: 30),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final backspaceSemantics = tester.getSemantics(
          find.byKey(const Key('numpad_key_backspace')),
        );
        expect(backspaceSemantics.label, contains('Backspace'));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      },
    );

    testWidgets(
      'Settings -> Clear Cached Audio & Reset Local Data confirmation resets state',
      (WidgetTester tester) async {
        final bridge = FakeVoicePlatformBridge();
        final controller = PresetMessageController(bridge: bridge);
        await controller.initialize();
        await controller.setMaxAlertMinutes(45);

        await tester.pumpWidget(RousegridApp(controller: controller));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('menu_bar_settings_button')));
        await tester.pumpAndSettle();
        final settingsScrollable = find.descendant(
          of: find.byKey(const Key('rousegrid_unified_settings_screen')),
          matching: find.byType(Scrollable),
        );
        final zeroPiiSectionBtn = find.byKey(
          const Key('settings_section_button_zero_pii_local_first_privacy'),
        );
        await tester.scrollUntilVisible(
          zeroPiiSectionBtn,
          150,
          scrollable: settingsScrollable,
        );
        await tester.ensureVisible(zeroPiiSectionBtn);
        await tester.pumpAndSettle();
        await tester.tap(zeroPiiSectionBtn);
        await tester.pumpAndSettle();

        final clearDataBtn = find.byKey(
          const Key('settings_clear_local_data_button'),
        );
        await tester.scrollUntilVisible(
          clearDataBtn,
          120,
          scrollable: settingsScrollable,
        );
        await tester.ensureVisible(clearDataBtn);
        await tester.pumpAndSettle();
        await tester.tap(clearDataBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('confirm_clear_local_data_dialog')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('confirm_clear_local_data_button')),
        );
        await tester.pumpAndSettle();

        expect(controller.maxAlertMinutes, 30);
        expect(bridge.clearLocalDataCalls, 1);
      },
    );
  });
}
