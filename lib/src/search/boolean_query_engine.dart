import 'dart:convert';

/// Searchable document abstraction used by Rousegrid's `Diemleaf` / `Tockslip` /
/// `Sheafmark` aligned Boolean and operator search engine.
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

  List<String> get _effectiveTagsLower {
    final out = <String>{
      for (final t in tags)
        if (t.trim().isNotEmpty) _normalizeTag(t),
      ...extractInlineHashtags(title),
      ...extractInlineHashtags(body),
    };
    out.remove('');
    return out.toList();
  }

  String get _combinedLower {
    final extra = fields.values.isEmpty
        ? ''
        : '\n${fields.values.join('\n').toLowerCase()}';
    final tagBlob = _effectiveTagsLower.map((t) => '#$t $t').join(' ');
    return '${id.toLowerCase()}\n${title.toLowerCase()}\n${body.toLowerCase()}\n'
        '${section.toLowerCase()}\n$tagBlob$extra';
  }

  List<String> get _loweredWords => _combinedLower
      .split(RegExp(r'[^\p{L}\p{N}_-]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();

  static String _normalizeTag(String raw) {
    var s = raw.trim().toLowerCase();
    while (s.startsWith('#')) {
      s = s.substring(1);
    }
    while (s.startsWith('/')) {
      s = s.substring(1);
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  /// Extracts inline `#hashtag` tokens from plain text (`#morning`, `#coffee-free`).
  static Set<String> extractInlineHashtags(String text) {
    if (text.isEmpty) return const <String>{};
    final matches = RegExp(
      r'(?:^|\s)#([\p{L}_][\p{L}\p{N}_/-]{0,63})',
      unicode: true,
    ).allMatches(text);
    final tags = <String>{};
    for (final m in matches) {
      final raw = m.group(1);
      if (raw != null) {
        final clean = _normalizeTag(raw);
        if (clean.isNotEmpty) {
          tags.add(clean);
        }
      }
    }
    return tags;
  }
}

enum _TokenType {
  lparen,
  rparen,
  andOp,
  orOp,
  notOp,
  term,
  around,
}

class _QueryToken {
  const _QueryToken({
    required this.type,
    this.value = '',
    this.rightValue = '',
    this.aroundDistance = 0,
    this.isPhrase = false,
    this.fieldQualifier,
  });

  final _TokenType type;
  final String value;
  final String rightValue;
  final int aroundDistance;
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

class _NoneNode extends _QueryNode {
  const _NoneNode();

  @override
  bool matches(SearchableRecord record) => false;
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

class _AroundNode extends _QueryNode {
  const _AroundNode({
    required this.leftTerm,
    required this.rightTerm,
    required this.distance,
  });

  final String leftTerm;
  final String rightTerm;
  final int distance;

  @override
  bool matches(SearchableRecord record) {
    final left = leftTerm.toLowerCase();
    final right = rightTerm.toLowerCase();
    if (left.isEmpty || right.isEmpty) return true;
    final words = record._loweredWords;
    final leftIndices = <int>[];
    final rightIndices = <int>[];
    for (int i = 0; i < words.length; i++) {
      final w = words[i];
      if (w == left || w.startsWith(left)) leftIndices.add(i);
      if (w == right || w.startsWith(right)) rightIndices.add(i);
    }
    final maxDelta = distance + 1 < 1 ? 1 : distance + 1;
    for (final l in leftIndices) {
      for (final r in rightIndices) {
        if ((l - r).abs() <= maxDelta) return true;
      }
    }
    return false;
  }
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
    if (targetNeedle.isEmpty && (fieldQualifier == null || fieldQualifier!.isEmpty)) {
      return true;
    }

    if (fieldQualifier != null && fieldQualifier!.isNotEmpty) {
      final key = fieldQualifier!.toLowerCase();
      if (key == 'has') {
        if (targetNeedle == 'tag' || targetNeedle == 'tags') {
          return record._effectiveTagsLower.isNotEmpty;
        }
        if (targetNeedle == 'notag' || targetNeedle == 'notags') {
          return record._effectiveTagsLower.isEmpty;
        }
      }
      if (key == 'is') {
        if (targetNeedle == 'tagged') {
          return record._effectiveTagsLower.isNotEmpty;
        }
        if (targetNeedle == 'untagged') {
          return record._effectiveTagsLower.isEmpty;
        }
        final statusVal = (record.fields['status'] ?? '').toLowerCase();
        if (statusVal.isNotEmpty && statusVal == targetNeedle) {
          return true;
        }
      }
      if (key == 'tag' || key == 'tags') {
        final normalizedNeedle = SearchableRecord._normalizeTag(targetNeedle);
        return record._effectiveTagsLower.any(
          (tag) => _matchTag(tag, normalizedNeedle),
        );
      }
      final String candidateSpace;
      if (key == 'section') {
        candidateSpace = record.section.toLowerCase();
      } else if (key == 'title' || key == 'intitle' || key == 'inheader') {
        candidateSpace = record.title.toLowerCase();
      } else if (key == 'body' || key == 'intext') {
        candidateSpace = record.body.toLowerCase();
      } else if (key == 'id') {
        candidateSpace = record.id.toLowerCase();
      } else {
        candidateSpace = (record.fields[key] ?? '').toLowerCase();
      }
      return _matchText(candidateSpace, targetNeedle);
    }

    return _matchText(record._combinedLower, targetNeedle);
  }

  bool _matchTag(String tagLower, String needle) {
    if (!isPhrase && needle.endsWith('*') && needle.length > 1) {
      final prefix = needle.substring(0, needle.length - 1);
      return tagLower.startsWith(prefix);
    }
    return tagLower == needle ||
        tagLower
            .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
            .contains(needle);
  }

  bool _matchText(String haystack, String needle) {
    if (!isPhrase && needle.endsWith('*') && needle.length > 1) {
      final prefix = needle.substring(0, needle.length - 1);
      final words = haystack.split(RegExp(r'[^\p{L}\p{N}_-]+', unicode: true));
      return words.any((w) => w.startsWith(prefix)) || haystack.contains(prefix);
    }
    if (isPhrase) {
      final normalizedHay = haystack
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .join(' ');
      final normalizedNeedle = needle
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .join(' ');
      return normalizedHay.contains(normalizedNeedle);
    }
    return haystack.contains(needle);
  }
}

/// Deterministic recursive-descent Boolean & search-operator engine modeled on
/// the `Diemleaf`, `Tockslip`, and `Sheafmark` reference standard:
/// - Boolean operators: `AND` (or space), `OR` / `|`, `NOT`
/// - Parentheses grouping: `(mandarin OR chinese) AND NOT coffee`
/// - Exact phrases: `"drink water"` / `"two seconds"`
/// - Exclusion prefix: `-coffee`, `-(tea OR espresso)`
/// - Prefix wildcards: `vibrat*`, `water*`
/// - Proximity operator: `coffee AROUND(4) water`
/// - Hashtag & tag triage: `#morning`, `tag:voice`, `has:tag`, `is:untagged`
/// - Field qualifiers: `lang:zh`, `index:2`, `intitle:reminder`, `section:privacy`
class BooleanQueryEngine {
  const BooleanQueryEngine._();

  static const int maxQueryUtf8Bytes = 2048;
  static const int maxNestingDepth = 32;

  static List<T> filter<T extends SearchableRecord>({
    required List<T> records,
    required String query,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return List<T>.from(records);
    }
    if (utf8.encode(trimmed).length > maxQueryUtf8Bytes) {
      return <T>[];
    }
    final effectiveQuery = trimmed.toLowerCase().startsWith('search:')
        ? trimmed.substring('search:'.length).trim()
        : trimmed;
    if (effectiveQuery.isEmpty) {
      return List<T>.from(records);
    }
    final rawTokens = _tokenize(effectiveQuery);
    final tokens = _foldAroundTokens(rawTokens);
    if (tokens.isEmpty) {
      return List<T>.from(records);
    }
    final parser = _BooleanParser(tokens);
    final ast = parser.parse();
    if (parser.overflowed) {
      return <T>[];
    }
    return records.where(ast.matches).toList();
  }

  static List<_QueryToken> _foldAroundTokens(List<_QueryToken> input) {
    final out = <_QueryToken>[];
    int i = 0;
    while (i < input.length) {
      if (i + 2 < input.length &&
          input[i].type == _TokenType.term &&
          input[i].fieldQualifier == null &&
          input[i + 1].type == _TokenType.term &&
          input[i + 2].type == _TokenType.term &&
          input[i + 2].fieldQualifier == null) {
        final dist = _parseAroundDistance(input[i + 1].value);
        if (dist != null) {
          out.add(
            _QueryToken(
              type: _TokenType.around,
              value: input[i].value,
              rightValue: input[i + 2].value,
              aroundDistance: dist,
            ),
          );
          i += 3;
          continue;
        }
      }
      out.add(input[i]);
      i++;
    }
    return out;
  }

  static int? _parseAroundDistance(String token) {
    final upper = token.toUpperCase();
    if (!upper.startsWith('AROUND(') || !upper.endsWith(')')) return null;
    final inner = upper.substring('AROUND('.length, upper.length - 1);
    final dist = int.tryParse(inner);
    if (dist == null || dist < 1 || dist > 100) return null;
    return dist;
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
      if (ch == '|') {
        tokens.add(const _QueryToken(type: _TokenType.orOp));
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

      // Read unquoted word / AROUND(N) / #tag / field:value / field:"phrase"
      final int start = i;
      while (i < n &&
          input[i].trim().isNotEmpty &&
          input[i] != '|' &&
          input[i] != '"') {
        if (input[i] == '(') {
          final soFar = input.substring(start, i).toUpperCase();
          if (soFar == 'AROUND') {
            final closeParen = input.indexOf(')', i + 1);
            if (closeParen != -1) {
              i = closeParen + 1;
              break;
            }
          }
          break;
        }
        if (input[i] == ')') {
          break;
        }
        i++;
      }
      final rawToken = input.substring(start, i);
      if (rawToken.isEmpty) {
        i++;
        continue;
      }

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
      } else if (rawToken.startsWith('#') && rawToken.length > 1) {
        tokens.add(
          _QueryToken(
            type: _TokenType.term,
            fieldQualifier: 'tag',
            value: rawToken.substring(1),
          ),
        );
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
  int _parenDepth = 0;
  bool overflowed = false;

  bool get _hasMore => _pos < _tokens.length && !overflowed;
  _QueryToken get _peek => _tokens[_pos];
  _QueryToken _consume() => _tokens[_pos++];

  _QueryNode parse() {
    final result = _parseOr();
    if (overflowed) return const _NoneNode();
    return result ?? const _AllNode();
  }

  _QueryNode? _parseOr() {
    _QueryNode? left = _parseAnd();
    while (_hasMore) {
      if (_peek.type == _TokenType.rparen) {
        if (_parenDepth > 0) break;
        _consume();
        continue;
      }
      if (_peek.type == _TokenType.orOp) {
        _consume();
        final right = _parseAnd();
        if (right == null) {
          break;
        }
        left = left == null ? right : _OrNode(left, right);
      } else {
        break;
      }
    }
    return left;
  }

  _QueryNode? _parseAnd() {
    _QueryNode? left = _parseUnary();
    while (_hasMore) {
      if (_peek.type == _TokenType.orOp) {
        break;
      }
      if (_peek.type == _TokenType.rparen) {
        if (_parenDepth > 0) break;
        _consume();
        continue;
      }
      if (_peek.type == _TokenType.andOp) {
        _consume();
        final right = _parseUnary();
        if (right == null) {
          break;
        }
        left = left == null ? right : _AndNode(left, right);
      } else {
        // Implicit AND between adjacent terms/groups.
        final right = _parseUnary();
        if (right == null) {
          break;
        }
        left = left == null ? right : _AndNode(left, right);
      }
    }
    return left;
  }

  _QueryNode? _parseUnary() {
    while (_hasMore &&
        (_peek.type == _TokenType.andOp ||
            _peek.type == _TokenType.orOp ||
            (_peek.type == _TokenType.rparen && _parenDepth == 0))) {
      _consume();
    }
    if (!_hasMore || (_peek.type == _TokenType.rparen && _parenDepth > 0)) {
      return null;
    }
    if (_peek.type == _TokenType.notOp) {
      _consume();
      final operand = _parseUnary();
      if (operand == null) {
        return null;
      }
      return _NotNode(operand);
    }
    return _parsePrimary();
  }

  _QueryNode? _parsePrimary() {
    while (_hasMore) {
      final tok = _peek;
      if (tok.type == _TokenType.rparen) {
        if (_parenDepth > 0) {
          return null;
        }
        _consume();
        continue;
      }
      if (tok.type == _TokenType.lparen) {
        _consume();
        _parenDepth++;
        if (_parenDepth > BooleanQueryEngine.maxNestingDepth) {
          overflowed = true;
          return null;
        }
        final inner = _parseOr();
        if (_hasMore && _peek.type == _TokenType.rparen) {
          _consume();
        }
        _parenDepth--;
        if (inner != null) {
          return inner;
        }
        continue;
      }
      if (tok.type == _TokenType.around) {
        _consume();
        return _AroundNode(
          leftTerm: tok.value,
          rightTerm: tok.rightValue,
          distance: tok.aroundDistance,
        );
      }
      if (tok.type == _TokenType.term) {
        _consume();
        if (tok.value.trim().isEmpty &&
            (tok.fieldQualifier == null || tok.fieldQualifier!.isEmpty)) {
          continue;
        }
        return _TermNode(
          value: tok.value,
          isPhrase: tok.isPhrase,
          fieldQualifier: tok.fieldQualifier,
        );
      }
      _consume();
    }
    return null;
  }
}
