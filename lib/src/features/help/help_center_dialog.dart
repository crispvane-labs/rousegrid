import 'package:material_ui/material_ui.dart';

import '../../search/boolean_query_engine.dart';
import '../../shortcuts/shortcut_keys_model.dart';
import '../../theme/keyboard_dismiss_helper.dart';
import '../../theme/rousegrid_monochrome_theme.dart';
import 'help_topics_repository.dart';

Future<void> showRousegridHelpDialog({
  required BuildContext context,
  String? initialTopicId,
  bool showOperatorChipsExpanded = false,
  RousegridShortcutBindings? shortcutBindings,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return RousegridHelpDialog(
        initialTopicId: initialTopicId,
        showOperatorChipsExpanded: showOperatorChipsExpanded,
        shortcutBindings: shortcutBindings,
      );
    },
  );
}

class RousegridHelpDialog extends StatefulWidget {
  const RousegridHelpDialog({
    super.key,
    this.initialTopicId,
    this.showOperatorChipsExpanded = false,
    this.shortcutBindings,
  });

  final String? initialTopicId;
  final bool showOperatorChipsExpanded;
  final RousegridShortcutBindings? shortcutBindings;

  @override
  State<RousegridHelpDialog> createState() => _RousegridHelpDialogState();
}

class _RousegridHelpDialogState extends State<RousegridHelpDialog> {
  late final TextEditingController _searchController;
  String _query = '';
  late bool _showOperators;
  String? _focusedTopicId;
  final Set<String> _tappedHelpButtons = <String>{};
  String? _activeHelpOperatorChipKey;

  static const List<MapEntry<String, String>> _operatorInsertChips = [
    MapEntry('AND', ' AND '),
    MapEntry('OR', ' OR '),
    MapEntry('NOT', 'NOT '),
    MapEntry('"phrase"', '"two seconds"'),
    MapEntry('(group)', '(mandarin OR voice) '),
    MapEntry('-exclude', '-coffee '),
    MapEntry('wildcard*', 'vibrat*'),
    MapEntry('section:', 'section:privacy'),
    MapEntry('tag:', 'tag:voice'),
  ];

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _showOperators = widget.showOperatorChipsExpanded;
    _focusedTopicId = widget.initialTopicId;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _insertOperatorSnippet(String snippet) {
    final current = _searchController.text;
    final next = current.isEmpty
        ? snippet.trimLeft()
        : (current.endsWith(' ') || snippet.startsWith(' ')
              ? '$current$snippet'
              : '$current $snippet');
    setState(() {
      _query = next;
      _focusedTopicId = null;
      _searchController.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final colorScheme = theme.colorScheme;
    final platformTopics = HelpTopicsRepository.entriesForPlatform(
      theme.platform,
      shortcutBindings: widget.shortcutBindings,
    );

    final List<HelpTopicEntry> filtered = BooleanQueryEngine.filter(
      records: platformTopics,
      query: _query,
    );

    // If opened for a specific topic while search query is empty, put it at top
    // while keeping all topics searchable.
    final List<HelpTopicEntry> ordered = List<HelpTopicEntry>.from(filtered);
    if (_query.trim().isEmpty && _focusedTopicId != null) {
      ordered.sort((a, b) {
        if (a.id == _focusedTopicId) return -1;
        if (b.id == _focusedTopicId) return 1;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.help_outline, color: colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Rousegrid Help',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: IconButton(
                      key: const Key('close_help_dialog_button'),
                      tooltip: 'Close Help',
                      style: RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                        isLight: isLight,
                        isTapped: _tappedHelpButtons.contains(
                          'close_help_dialog_button',
                        ),
                      ),
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        setState(
                          () => _tappedHelpButtons.add(
                            'close_help_dialog_button',
                          ),
                        );
                        RousegridKeyboardDismiss.hide(context);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Fixed top item: Search Help (Tockslip / Sheafmark Boolean Search)
              TextField(
                key: const Key('help_search_textfield'),
                controller: _searchController,
                autofocus: widget.initialTopicId == null,
                onTapOutside: RousegridKeyboardDismiss.onTextFieldTapOutside,
                onChanged: (val) {
                  setState(() {
                    _query = val;
                    _focusedTopicId = null;
                  });
                },
                decoration: InputDecoration(
                  labelText: 'Search Help (Boolean: AND, OR, NOT, "...", tag:)',
                  hintText: 'e.g., (mandarin OR voice) AND NOT legal',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          key: const Key('clear_help_search_button'),
                          tooltip: 'Clear search query',
                          style:
                              RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                                isLight: isLight,
                                isTapped: _tappedHelpButtons.contains(
                                  'clear_help_search_button',
                                ),
                              ),
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            setState(() {
                              _tappedHelpButtons.add(
                                'clear_help_search_button',
                              );
                              _query = '';
                              _searchController.clear();
                            });
                          },
                        )
                      : IconButton(
                          key: const Key('toggle_operator_bar_button'),
                          tooltip: 'Toggle Insert Search Operator chips',
                          style:
                              RousegridMonochromeTheme.tappedAwareIconButtonStyle(
                                isLight: isLight,
                                isTapped:
                                    _showOperators ||
                                    _tappedHelpButtons.contains(
                                      'toggle_operator_bar_button',
                                    ),
                              ),
                          icon: Icon(
                            _showOperators ? Icons.expand_less : Icons.tune,
                          ),
                          onPressed: () {
                            setState(() {
                              _tappedHelpButtons.add(
                                'toggle_operator_bar_button',
                              );
                              _showOperators = !_showOperators;
                            });
                          },
                        ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),

              Expanded(
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    if (_showOperators)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final chip in _operatorInsertChips)
                                MonochromeTrackableActionChip(
                                  chipKey: Key(
                                    'insert_operator_chip_${chip.key}',
                                  ),
                                  label: chip.key,
                                  isTapped:
                                      _activeHelpOperatorChipKey == chip.key,
                                  onPressed: () {
                                    _activeHelpOperatorChipKey = chip.key;
                                    _insertOperatorSnippet(chip.value);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            '${ordered.length} matching '
                            '${ordered.length == 1 ? 'topic' : 'topics'}',
                            key: const Key('help_results_count_text'),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (ordered.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              'No Help topics match "$_query". Try broadening '
                              'your Boolean operators or clearing filters.',
                              key: const Key('help_empty_results_text'),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      SliverList.separated(
                        itemCount: ordered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final topic = ordered[index];
                          final isHighlighted = topic.id == _focusedTopicId;
                          return Card(
                            key: Key('help_topic_card_${topic.id}'),
                            elevation: 0,
                            color: colorScheme.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: colorScheme.outline,
                                width: isHighlighted ? 2.0 : 1.0,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Semantics(
                                        header: true,
                                        child: Text(
                                          topic.title,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colorScheme.surface,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: colorScheme.outline,
                                            width: 1.0,
                                          ),
                                        ),
                                        child: Text(
                                          'section:${topic.section}',
                                          style: theme.textTheme.labelSmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    topic.body,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
