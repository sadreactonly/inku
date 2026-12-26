import 'dart:convert';

import 'package:ink_documents/ink_documents.dart';

/// Find a passage or restore an existing annotation, returning detached data.
/// The app supplies the adapter, layout options and persistence.
Future<({String snippet, String? saved, int page})?> readPassage(
  DocumentEngine engine,
  String path,
  String key,
  LayoutOptions options, {
  required String query,
  String? saved,
}) async {
  final session = await DocumentSession.open(engine, path, documentKey: key);
  try {
    final layout = await session.layout(options);
    if (saved != null) {
      if (!session.capabilities.ranges)
        throw const DocumentException(DocumentFailure.unsupported);
      final range = await layout.resolveRange(
        DocumentRange.fromJson(jsonDecode(saved)),
      );
      final first = await range.fragment(range.start.page);
      return (snippet: first.text, saved: saved, page: range.start.page);
    }
    if (!session.capabilities.search) return null;
    SearchCursor? cursor;
    do {
      final batch = await layout.search(
        query,
        cursor: cursor,
        maxPages: 2,
        maxHits: 1,
      );
      if (batch.hits.isNotEmpty) {
        final hit = batch.hits.first;
        final anchor = session.capabilities.ranges
            ? jsonEncode(await session.captureRange(hit.range))
            : null;
        return (
          snippet: hit.snippet,
          saved: anchor,
          page: hit.range.start.page,
        );
      }
      cursor = batch.next;
    } while (cursor != null);
    return null;
  } finally {
    await session.close();
  }
}
