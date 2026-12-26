part of '../ink_documents.dart';

/// Opt in only if extraction offsets survive reopening this document revision.
abstract interface class FixedRangeBackend implements TextBackend {}

/// At page breaks, resolve an exclusive end to the preceding page's end.
abstract interface class ReflowRangeBackend
    implements TextBackend, ReflowBackend {
  Future<String> textAnchor(
    TextPosition position, {
    required bool exclusiveEnd,
    required DocumentLimits limits,
  });
  Future<TextPosition?> textPosition(
    String anchor, {
    required bool exclusiveEnd,
    required DocumentLimits limits,
  });
}

TextPosition _fixedPosition(Object? value) {
  if (value case {'page': int page, 'offset': int offset}
      when value.length == 2 &&
          page >= 0 &&
          offset >= 0 &&
          offset <= documentLimits.text)
    return (page: page, offset: offset);
  throw _invalid;
}

Map<String, int> _encodePosition(TextPosition p) => {
  'page': p.page,
  'offset': p.offset,
};

/// Versioned text boundary pair. Independent of page-start bookmarks.
final class DocumentRange {
  DocumentRange._(
    this.namespace,
    this.documentKey,
    this.kind,
    this._start,
    this._end,
  );
  final String namespace, documentKey;
  final LayoutKind kind;
  final Object _start, _end;

  Map<String, Object> toJson() => {
    'version': 1,
    'adapter': namespace,
    'document': documentKey,
    'kind': kind.name,
    'start': kind == LayoutKind.fixed
        ? _encodePosition(_start as TextPosition)
        : _start,
    'end': kind == LayoutKind.fixed
        ? _encodePosition(_end as TextPosition)
        : _end,
  };

  factory DocumentRange.fromJson(Object? json) {
    if (json
        case {
          'version': int v,
          'adapter': String ns,
          'document': String key,
          'kind': String kind,
          'start': Object a,
          'end': Object b,
        }
        when json.length == 6 &&
            v == 1 &&
            _validString(ns, documentLimits.token) &&
            _validString(key, documentLimits.token)) {
      if (kind == 'fixed') {
        final start = _fixedPosition(a), end = _fixedPosition(b);
        if (!_before(start, end)) throw _invalid;
        return DocumentRange._(ns, key, LayoutKind.fixed, start, end);
      }
      if (kind == 'reflowable' &&
          a is String &&
          b is String &&
          a != b &&
          _validString(a, documentLimits.token) &&
          _validString(b, documentLimits.token)) {
        return DocumentRange._(ns, key, LayoutKind.reflowable, a, b);
      }
    }
    throw _invalid;
  }
}

extension RangeCapture on DocumentSession {
  Future<DocumentRange> captureRange(TextSelection selection) => _run(() async {
    _validate(selection._layout);
    if (!capabilities.ranges) throw _unsupported;
    if (!_validString(_namespace, documentLimits.token) ||
        !_validString(_key, documentLimits.token))
      throw _invalid;
    await selection._layout._validateRange(selection.start, selection.end);
    if (kind == LayoutKind.fixed)
      return DocumentRange._(
        _namespace,
        _key,
        kind,
        selection.start,
        selection.end,
      );
    Future<String> anchor(TextPosition p, bool end) async {
      final token = await _engineCall(
        DocumentFailure.invalidLocation,
        () => (_backend as ReflowRangeBackend).textAnchor(
          p,
          exclusiveEnd: end,
          limits: documentLimits,
        ),
      );
      if (!_validString(token, documentLimits.token)) throw _invalid;
      return token;
    }

    final a = await anchor(selection.start, false),
        b = await anchor(selection.end, true);
    if (a == b) throw _invalid;
    return DocumentRange._(_namespace, _key, kind, a, b);
  });
}

extension RangeResolution on DocumentLayout {
  Future<void> _validateRange(TextPosition a, TextPosition b) async {
    if (!_before(a, b) || a.page < 0 || b.page >= pageCount) throw _invalid;
    final first = await _read(a.page);
    final last = a.page == b.page ? first : await _read(b.page);
    if (!_boundary(first.text, a.offset) || !_boundary(last.text, b.offset))
      throw _invalid;
    if (a.offset == first.text.length &&
        b.offset == 0 &&
        first.separator.isEmpty) {
      // Never scan arbitrary intervening pages from an untrusted anchor.
      throw _invalid;
    }
  }

  Future<TextSelection> resolveRange(DocumentRange range) =>
      _session._run(() async {
        _session._validate(this);
        if (!_session.capabilities.ranges) throw _unsupported;
        if (range.namespace != _session._namespace ||
            range.documentKey != _session._key ||
            range.kind != _session.kind)
          throw _invalid;
        Future<TextPosition> position(Object token, bool end) async {
          if (token is TextPosition) return token;
          final point = await _engineCall(
            DocumentFailure.invalidLocation,
            () => (_session._backend as ReflowRangeBackend).textPosition(
              token as String,
              exclusiveEnd: end,
              limits: documentLimits,
            ),
          );
          if (point == null) throw _invalid;
          return point;
        }

        final a = await position(range._start, false),
            b = await position(range._end, true);
        await _validateRange(a, b);
        return TextSelection._(this, a, b);
      });
}
