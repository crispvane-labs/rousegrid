/// Searchable document abstraction used by Rousegrid's `Tockslip` / `Sheafmark`
/// aligned Boolean and operator search engine.
class SearchableRecord {
  const SearchableRecord({
    required this.id,
    required this.title,
    required this.body,
    this.section = '',
    this.tags = const <String>[],
    this.fields = const <String, String>{},
  });

  final String id;
  final String title;
  final String body;
  final String section;
  final List<String> tags;
  final Map<String, String> fields;

  String get _combinedLower =>
      '${title.toLowerCase()}\n${body.toLowerCase()}\n'
      '${section.toLowerCase()}\n${tags.join(' ').toLowerCase()}';
}

enum _TokenType {
  lparen,
  rparen,
  andOp,
  orOp,
  notOp,
  term,
}

class _QueryToken {
  const _QueryToken({
    required this.type,
    this.value = '',
    this.isPhrase = false,
    this.fieldQualifier,
  });

  final _TokenType type;
  final String value;
  final bool isPhrase;
  final String? fieldQualifier;
}

abstract class _QueryNode {
  const _QueryNode();
  bool matches(SearchableRecord record);
}

class _AllNode extends _QueryNode {
  const _AllNode();

  @override
  bool matches(SearchableRecord record) => true;
}

class _AndNode extends _QueryNode {
  const _AndNode(this.left, this.right);
  final _QueryNode left;
  final _QueryNode right;

  @override
  bool matches(SearchableRecord record) =>
      left.matches(record) && right.matches(record);
}

class _OrNode extends _QueryNode {
  const _OrNode(this.left, this.right);
  final _QueryNode left;
  final _QueryNode right;

  @override
  bool matches(SearchableRecord record) =>
      left.matches(record) || right.matches(record);
}

class _NotNode extends _QueryNode {
  const _NotNode(this.child);
  final _QueryNode child;

  @override
  bool matches(SearchableRecord record) => !child.matches(record);
}

class _TermNode extends _QueryNode {
  const _TermNode({
    required this.value,
    required this.isPhrase,
    this.fieldQualifier,
  });

  final String value;
  final bool isPhrase;
  final String? fieldQualifier;

  @override
  bool matches(SearchableRecord record) {
    final targetNeedle = value.toLowerCase();
    if (targetNeedle.isEmpty) return true;

    if (fieldQualifier != null && fieldQualifier!.isNotEmpty) {
      final key = fieldQualifier!.toLowerCase();
      final String candidateSpace;
      if (key == 'section') {
        candidateSpace = record.section.toLowerCase();
      } else if (key == 'tag' || key == 'tags') {
        candidateSpace = record.tags.join(' ').toLowerCase();
      } else if (key == 'title') {
        candidateSpace = record.title.toLowerCase();
      } else {
        candidateSpace = (record.fields[key] ?? '').toLowerCase();
      }
      return _matchText(candidateSpace, targetNeedle);
    }

    return _matchText(record._combinedLower, targetNeedle);
  }

  bool _matchText(String haystack, String needle) {
    if (!isPhrase && needle.endsWith('*') && needle.length > 1) {
      final prefix = needle.substring(0, needle.length - 1);
      final words = haystack.split(RegExp(r'[^\p{L}\p{N}_-]+', unicode: true));
      return words.any((w) => w.startsWith(prefix));
    }
    return haystack.contains(needle);
  }
}

/// Deterministic recursive-descent Boolean & search-operator engine modeled on
/// the `Tockslip` and `Sheafmark` macOS reference standard:
/// - Boolean operators: `AND`, `OR`, `NOT` (with implicit `AND` between terms)
/// - Parentheses grouping: `(mandarin OR chinese) AND NOT coffee`
/// - Exact phrases: `"two seconds"`
/// - Exclusion prefix: `-vibration`
/// - Prefix wildcards: `vibrat*`
/// - Field/scope qualifiers: `section:privacy`, `tag:voice`, `title:alarm`
class BooleanQueryEngine {
  const BooleanQueryEngine._();

  static List<T> filter<T extends SearchableRecord>({
    required List<T> records,
    required String query,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return List<T>.from(records);
    }
    final tokens = _tokenize(trimmed);
    if (tokens.isEmpty) {
      return List<T>.from(records);
    }
    final parser = _BooleanParser(tokens);
    final ast = parser.parse();
    return records.where(ast.matches).toList();
  }

  static List<_QueryToken> _tokenize(String input) {
    final tokens = <_QueryToken>[];
    int i = 0;
    final n = input.length;

    while (i < n) {
      final ch = input[i];
      if (ch.trim().isEmpty) {
        i++;
        continue;
      }
      if (ch == '(') {
        tokens.add(const _QueryToken(type: _TokenType.lparen));
        i++;
        continue;
      }
      if (ch == ')') {
        tokens.add(const _QueryToken(type: _TokenType.rparen));
        i++;
        continue;
      }
      if (ch == '-' && i + 1 < n && input[i + 1].trim().isNotEmpty) {
        tokens.add(const _QueryToken(type: _TokenType.notOp));
        i++;
        continue;
      }
      if (ch == '"') {
        final closeIdx = input.indexOf('"', i + 1);
        if (closeIdx == -1) {
          final rest = input.substring(i + 1).trim();
          if (rest.isNotEmpty) {
            tokens.add(
              _QueryToken(type: _TokenType.term, value: rest, isPhrase: true),
            );
          }
          break;
        } else {
          final phrase = input.substring(i + 1, closeIdx).trim();
          if (phrase.isNotEmpty) {
            tokens.add(
              _QueryToken(type: _TokenType.term, value: phrase, isPhrase: true),
            );
          }
          i = closeIdx + 1;
          continue;
        }
      }

      // Read unquoted word / field:value / field:"phrase"
      int start = i;
      while (i < n &&
          input[i].trim().isNotEmpty &&
          input[i] != '(' &&
          input[i] != ')' &&
          input[i] != '"') {
        i++;
      }
      final rawToken = input.substring(start, i);

      // Check `field:"quoted value"` pattern
      if (rawToken.endsWith(':') && i < n && input[i] == '"') {
        final fieldName = rawToken.substring(0, rawToken.length - 1);
        final closeIdx = input.indexOf('"', i + 1);
        final String fieldVal;
        if (closeIdx == -1) {
          fieldVal = input.substring(i + 1).trim();
          i = n;
        } else {
          fieldVal = input.substring(i + 1, closeIdx).trim();
          i = closeIdx + 1;
        }
        if (fieldVal.isNotEmpty) {
          tokens.add(
            _QueryToken(
              type: _TokenType.term,
              value: fieldVal,
              isPhrase: true,
              fieldQualifier: fieldName,
            ),
          );
        }
        continue;
      }

      final upper = rawToken.toUpperCase();
      if (upper == 'AND') {
        tokens.add(const _QueryToken(type: _TokenType.andOp));
      } else if (upper == 'OR') {
        tokens.add(const _QueryToken(type: _TokenType.orOp));
      } else if (upper == 'NOT') {
        tokens.add(const _QueryToken(type: _TokenType.notOp));
      } else if (rawToken.contains(':') &&
          !rawToken.startsWith(':') &&
          !rawToken.endsWith(':')) {
        final colon = rawToken.indexOf(':');
        tokens.add(
          _QueryToken(
            type: _TokenType.term,
            fieldQualifier: rawToken.substring(0, colon),
            value: rawToken.substring(colon + 1),
          ),
        );
      } else {
        tokens.add(_QueryToken(type: _TokenType.term, value: rawToken));
      }
    }
    return tokens;
  }
}

class _BooleanParser {
  _BooleanParser(this._tokens);

  final List<_QueryToken> _tokens;
  int _pos = 0;

  bool get _hasMore => _pos < _tokens.length;
  _QueryToken get _peek => _tokens[_pos];
  _QueryToken _consume() => _tokens[_pos++];

  _QueryNode parse() {
    if (!_hasMore) return const _AllNode();
    return _parseOr();
  }

  _QueryNode _parseOr() {
    _QueryNode node = _parseAnd();
    while (_hasMore && _peek.type == _TokenType.orOp) {
      _consume();
      if (!_hasMore) break;
      final right = _parseAnd();
      node = _OrNode(node, right);
    }
    return node;
  }

  _QueryNode _parseAnd() {
    _QueryNode node = _parseUnary();
    while (_hasMore) {
      if (_peek.type == _TokenType.andOp) {
        _consume();
        if (!_hasMore) break;
        node = _AndNode(node, _parseUnary());
      } else if (_peek.type == _TokenType.term ||
          _peek.type == _TokenType.notOp ||
          _peek.type == _TokenType.lparen) {
        // Implicit AND between adjacent terms/groups.
        node = _AndNode(node, _parseUnary());
      } else {
        break;
      }
    }
    return node;
  }

  _QueryNode _parseUnary() {
    if (_hasMore && _peek.type == _TokenType.notOp) {
      _consume();
      if (!_hasMore) return const _AllNode();
      return _NotNode(_parseUnary());
    }
    return _parsePrimary();
  }

  _QueryNode _parsePrimary() {
    if (!_hasMore) return const _AllNode();
    final tok = _peek;
    if (tok.type == _TokenType.lparen) {
      _consume();
      if (_hasMore && _peek.type == _TokenType.rparen) {
        _consume();
        return const _AllNode();
      }
      final inner = _parseOr();
      if (_hasMore && _peek.type == _TokenType.rparen) {
        _consume();
      }
      return inner;
    }
    if (tok.type == _TokenType.term) {
      _consume();
      return _TermNode(
        value: tok.value,
        isPhrase: tok.isPhrase,
        fieldQualifier: tok.fieldQualifier,
      );
    }
    // Unexpected stray operator/rparen — skip safely without throwing.
    _consume();
    return _hasMore ? _parsePrimary() : const _AllNode();
  }
}
