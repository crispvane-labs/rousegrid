import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rousegrid/main.dart';
import 'package:rousegrid/src/features/help/help_topics_repository.dart';
import 'package:rousegrid/src/features/preset_message/preset_message_controller.dart';
import 'package:rousegrid/src/search/boolean_query_engine.dart';

import 'preset_message_unit_test.dart';

void main() {
  group('BooleanQueryEngine (Tockslip / Sheafmark standard)', () {
    final topics = HelpTopicsRepository.entriesForPlatform(TargetPlatform.iOS);

    test('supports AND, OR, NOT, parentheses grouping, and -exclusion', () {
      final res = BooleanQueryEngine.filter(
        records: topics,
        query: '(mandarin OR zero-pii) AND NOT korean',
      );
      final ids = res.map((e) => e.id).toSet();
      expect(ids, containsAll(['features_and_usage', 'privacy_and_security']));
      expect(ids, isNot(contains('legal_and_licenses')));

      final excluded = BooleanQueryEngine.filter(
        records: topics,
        query: 'rousegrid -trademark -vulnerability',
      );
      final excludedIds = excluded.map((e) => e.id).toSet();
      expect(excludedIds, isNot(contains('legal_and_licenses')));
      expect(excludedIds, isNot(contains('report_a_concern')));
    });

    test('supports exact phrases, prefix wildcards (*), and field qualifiers', () {
      final exactPhrase = BooleanQueryEngine.filter(
        records: topics,
        query: '"two seconds"',
      );
      expect(
        exactPhrase.map((e) => e.id),
        containsAll(['features_and_usage', 'search_operator_reference']),
      );

      final wildcard = BooleanQueryEngine.filter(
        records: topics,
        query: 'vibrat*',
      );
      expect(wildcard.map((e) => e.id), contains('features_and_usage'));

      final scoped = BooleanQueryEngine.filter(
        records: topics,
        query: 'section:privacy AND tag:masvs',
      );
      expect(scoped.map((e) => e.id).toList(), ['privacy_and_security']);
    });

    test('handles unclosed quotes and unmatched parentheses safely without throwing', () {
      expect(
        () => BooleanQueryEngine.filter(
          records: topics,
          query: '("two seconds OR AND )',
        ),
        returnsNormally,
      );
    });
  });

  group('HelpTopicsRepository alphabetical & platform About placement rules', () {
    test('omits About from Help on macOS and Windows while keeping strict alphabetical order', () {
      for (final desktop in [TargetPlatform.macOS, TargetPlatform.windows]) {
        final list = HelpTopicsRepository.entriesForPlatform(desktop);
        final titles = list.map((e) => e.title).toList();
        expect(titles, isNot(contains('About')));
        final sorted = List<String>.from(titles)
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        expect(titles, equals(sorted));
      }
    });

    test('includes About in strict alphabetical order on iOS and Android', () {
      for (final mobile in [TargetPlatform.iOS, TargetPlatform.android]) {
        final list = HelpTopicsRepository.entriesForPlatform(mobile);
        final titles = list.map((e) => e.title).toList();
        expect(titles.first, 'About');
        final sorted = List<String>.from(titles)
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        expect(titles, equals(sorted));
      }
    });
  });

  testWidgets(
    'Unified single Settings button integrates Help, keeps Search Settings fixed at top, and filters sections live',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge();
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      await tester.pumpWidget(RousegridApp(controller: controller));
      await tester.pumpAndSettle();

      // Separate 'Help' button is integrated into the single 'Settings' button.
      expect(find.byKey(const Key('menu_bar_help_button')), findsNothing);
      final settingsBtn = find.byKey(const Key('menu_bar_settings_button'));
      expect(settingsBtn, findsOneWidget);

      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();

      // Search Settings is fixed as the top nested button above About.
      final searchSettingsBtn = find.byKey(
        const Key('settings_search_toggle_button'),
      );
      final aboutBtn = find.byKey(
        const Key('settings_section_button_about'),
      );
      expect(searchSettingsBtn, findsOneWidget);
      expect(aboutBtn, findsOneWidget);
      expect(
        tester.getTopLeft(searchSettingsBtn).dy,
        lessThan(tester.getTopLeft(aboutBtn).dy),
      );

      // Expand Search Settings, toggle operator chips, and filter sections live.
      await tester.tap(searchSettingsBtn);
      await tester.pumpAndSettle();

      final searchField = find.byKey(const Key('settings_search_textfield'));
      expect(searchField, findsOneWidget);
      await tester.tap(
        find.byKey(const Key('toggle_settings_operator_bar_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings_insert_operator_chip_AND')),
        findsOneWidget,
      );

      await tester.enterText(searchField, 'section:privacy AND masvs');
      await tester.pumpAndSettle();

      expect(find.text('Matching sections: 1'), findsOneWidget);
      // Single match auto-expands Privacy & Security card!
      expect(
        find.byKey(const Key('settings_section_card_privacy_and_security')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('close_settings_screen_button')));
      await tester.pumpAndSettle();
      expect(searchField, findsNothing);
    },
  );
}
