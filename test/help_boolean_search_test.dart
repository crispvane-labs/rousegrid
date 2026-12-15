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
    'Feature 6 UI orders Help before Settings alphabetically, keeps Search Help fixed at top, and filters topics live',
    (WidgetTester tester) async {
      final bridge = FakeVoicePlatformBridge();
      final controller = PresetMessageController(bridge: bridge);
      await controller.initialize();

      await tester.pumpWidget(RousegridApp(controller: controller));
      await tester.pumpAndSettle();

      final helpBtn = find.byKey(const Key('menu_bar_help_button'));
      final settingsBtn = find.byKey(const Key('menu_bar_settings_button'));
      expect(helpBtn, findsOneWidget);
      expect(settingsBtn, findsOneWidget);

      // Alphabetical order on menu bar row: Help appears left of Settings.
      expect(
        tester.getTopLeft(helpBtn).dx,
        lessThan(tester.getTopLeft(settingsBtn).dx),
      );

      // Open Help menu -> Search Help is fixed as the top item.
      await tester.tap(helpBtn);
      await tester.pumpAndSettle();
      final searchHelpItem = find.byKey(const Key('help_menu_item_search_help'));
      final featuresItem = find.byKey(
        const Key('help_menu_item_features_and_usage'),
      );
      expect(searchHelpItem, findsOneWidget);
      expect(featuresItem, findsOneWidget);
      expect(
        tester.getTopLeft(searchHelpItem).dy,
        lessThan(tester.getTopLeft(featuresItem).dy),
      );

      // Tap Insert Search Operator -> opens dialog with operator chips & Search Help box.
      await tester.tap(
        find.byKey(const Key('help_menu_item_insert_search_operator')),
      );
      await tester.pumpAndSettle();

      final searchField = find.byKey(const Key('help_search_textfield'));
      expect(searchField, findsOneWidget);
      await tester.enterText(searchField, 'section:privacy AND zero-pii');
      await tester.pumpAndSettle();

      expect(find.text('1 matching topic'), findsOneWidget);
      expect(
        find.byKey(const Key('help_topic_card_privacy_and_security')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('close_help_dialog_button')));
      await tester.pumpAndSettle();
      expect(searchField, findsNothing);
    },
  );
}
