part of '../ink_documents.dart';

typedef SearchHit = ({TextSelection range, String snippet});
typedef SearchBatch = ({List<SearchHit> hits, SearchCursor? next});

// A compact circular suffix avoids allocating records for every scanned rune.
final class _Suffix {
  _Suffix(int capacity)
    : runes = Uint32List(capacity),
      pages = Int64List(capacity),
      offsets = Uint32List(capacity);
  _Suffix.copy(_Suffix other)
    : runes = Uint32List.fromList(other.runes),
      pages = Int64List.fromList(other.pages),
      offsets = Uint32List.fromList(other.offsets),
      next = other.next,
      count = other.count;
  final Uint32List runes, offsets;
  final Int64List pages;
  int next = 0, count = 0;

  void add(int rune, int page, int offset) {
    runes[next] = rune;
    pages[next] = page;
    offsets[next] = offset;
    next = (next + 1) % runes.length;
    if (count < runes.length) count++;
  }

  TextPosition start(int length) {
    final i = (next - length) % runes.length;
    return (page: pages[i], offset: offsets[i]);
  }

  String snippet() => String.fromCharCodes(
    Iterable.generate(count, (i) => runes[(next - count + i) % runes.length]),
  );
}

/// Resume state holds a bounded suffix, never a page or an active operation.
final class SearchCursor {
  SearchCursor._(
    this._layout,
    this._query,
    this._sensitive,
    this._position,
    this._matched,
    this._history,
  );
  final DocumentLayout _layout;
  final String _query;
  final bool _sensitive;
  final TextPosition _position;
  final int _matched;
  final _Suffix _history;
}

int _fold(int rune, bool sensitive) {
  if (sensitive) return rune;
  if (rune < 128) return rune >= 65 && rune <= 90 ? rune + 32 : rune;
  return String.fromCharCode(rune).toLowerCase().runes.first;
}

// Prefix lengths allow a partial match to continue across arbitrary page cuts.
List<int> _prefix(List<int> query) {
  final table = List.filled(query.length, 0);
  var n = 0;
  for (var i = 1; i < query.length; i++) {
    while (n > 0 && query[i] != query[n]) {
      n = table[n - 1];
    }
    if (query[i] == query[n]) n++;
    table[i] = n;
  }
  return table;
}

extension DocumentSearch on DocumentLayout {
  Future<SearchBatch> search(
    String query, {
    bool caseSensitive = true,
    int maxPages = 4,
    int maxHits = 16,
    SearchCursor? cursor,
  }) => _session._run(() async {
    _session._validate(this);
    if (!_session.capabilities.search) throw _unsupported;
    if (query.isEmpty ||
        query.length > 512 ||
        !_unicode(query) ||
        maxPages < 1 ||
        maxPages > 32 ||
        maxHits < 1 ||
        maxHits > 128) {
      throw ArgumentError('Invalid search parameters');
    }
    if (cursor != null) {
      if (cursor._layout != this) throw StateError('Foreign search cursor');
      if (cursor._query != query || cursor._sensitive != caseSensitive)
        throw ArgumentError('Search options changed');
    }
    final pattern = query.runes.map((r) => _fold(r, caseSensitive)).toList();
    final prefix = _prefix(pattern);
    final history = cursor == null
        ? _Suffix(pattern.length + 32)
        : _Suffix.copy(cursor._history);
    var matched = cursor?._matched ?? 0;
    var page = cursor?._position.page ?? 0;
    var offset = cursor?._position.offset ?? 0;
    final hits = <SearchHit>[];
    SearchBatch batch() => (
      hits: List<SearchHit>.unmodifiable(hits),
      next: page == pageCount
          ? null
          : SearchCursor._(
              this,
              query,
              caseSensitive,
              (page: page, offset: offset),
              matched,
              history,
            ),
    );

    for (var scanned = 0; scanned < maxPages && page < pageCount; scanned++) {
      final data = await _read(page);
      final text = data.text;
      final separator = page + 1 < pageCount ? data.separator : '';
      if (!_boundary(text, offset)) throw _malformed;
      final length = text.length + separator.length;
      while (offset < length) {
        final start = offset;
        final isSeparator = offset == text.length;
        var rune = isSeparator
            ? separator.codeUnitAt(0)
            : text.codeUnitAt(offset);
        offset++;
        if (_high(rune)) {
          rune =
              0x10000 +
              ((rune - 0xd800) << 10) +
              text.codeUnitAt(offset++) -
              0xdc00;
        }
        history.add(rune, page, start);
        final folded = _fold(rune, caseSensitive);
        while (matched > 0 && pattern[matched] != folded) {
          matched = prefix[matched - 1];
        }
        if (pattern[matched] == folded) matched++;
        if (matched != pattern.length) continue;
        final first = history.start(pattern.length);
        final end = isSeparator
            ? (page: page + 1, offset: 0)
            : (page: page, offset: offset);
        hits.add((
          range: TextSelection._(this, first, end),
          snippet: history.snippet(),
        ));
        matched = 0;
        if (hits.length == maxHits) {
          if (offset == length) {
            page++;
            offset = 0;
          }
          return batch();
        }
      }
      page++;
      offset = 0;
    }
    return batch();
  });
}
