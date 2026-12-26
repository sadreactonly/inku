part of '../ink_documents.dart';

const _invalid = DocumentException(DocumentFailure.invalidLocation);

/// A durable passage or fixed page and normalized viewport point.
/// Deserialize the result of jsonDecode with [DocumentLocation.fromJson].
final class DocumentLocation {
  DocumentLocation._(
    this.namespace,
    this.documentKey,
    this._anchor,
    this._page,
    this.point,
  );

  final String namespace, documentKey;
  final String? _anchor;
  final int? _page;
  final PagePoint? point;

  Map<String, Object> toJson() => {
    'version': 1,
    'adapter': namespace,
    'document': documentKey,
    'payload': switch (point) {
      null => {'anchor': _anchor!},
      final p => {'page': _page!, 'x': p.x, 'y': p.y},
    },
  };

  factory DocumentLocation.fromJson(Object? json) {
    if (json case {
      'version': int version,
      'adapter': String adapter,
      'document': String key,
      'payload': Map payload,
    } when version == 1 && adapter.trim().isNotEmpty && key.trim().isNotEmpty) {
      if (payload case {
        'anchor': String anchor,
      } when payload.length == 1 && anchor.trim().isNotEmpty) {
        return DocumentLocation._(adapter, key, anchor, null, null);
      }
      if (payload case {'page': int page, 'x': num x, 'y': num y}
          when payload.length == 3 &&
              page >= 0 &&
              x >= 0 &&
              x <= 1 &&
              y >= 0 &&
              y <= 1) {
        return DocumentLocation._(adapter, key, null, page, (
          x: x.toDouble(),
          y: y.toDouble(),
        ));
      }
    }
    throw _invalid;
  }
}
