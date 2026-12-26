import 'dart:async';
import 'dart:typed_data';

import 'package:ink_documents/ink_documents.dart';
import 'package:test/test.dart';
import 'fixtures.dart';
import 'reading_fixtures.dart';

Matcher failure(DocumentFailure f) =>
    throwsA(isA<DocumentException>().having((e) => e.failure, 'failure', f));
final unsupported = failure(DocumentFailure.unsupported);
final malformed = failure(DocumentFailure.malformed);
final invalid = failure(DocumentFailure.invalidLocation);

void main() {
  for (final kind in LayoutKind.values) {
    test('legacy ${kind.name} adapters need no extensions', () async {
      final engine = FixtureEngine(kind);
      final s = await DocumentSession.open(engine, 'book', documentKey: 'old');
      addTearDown(s.close);
      final l = await s.layout(engine.options());
      final p = await l.page(0);
      expect(s.capabilities.metadata, isFalse);
      expect((await s.metadata).title, 'Test book');
      expect(s.capabilities.ranges, isFalse);
      await expectLater(s.cover(maxWidth: 1, maxHeight: 1), unsupported);
      await expectLater(l.outline(), unsupported);
      await expectLater(l.links(p), unsupported);
      await expectLater(l.text(p), unsupported);
      await expectLater(l.search('x'), unsupported);
      final old = DocumentLocation.fromJson({
        'version': 1,
        'adapter': engine.namespace,
        'document': 'old',
        'payload': kind == LayoutKind.fixed
            ? {'page': 0, 'x': 0, 'y': 0}
            : {'anchor': '0:0'},
      });
      expect((await l.resolve(old)).index, 0);
    });
  }

  group('optional features', () {
    late FixedBook b;
    late DocumentSession s;
    late DocumentLayout l;
    late DocumentPage p;
    setUp(() async {
      b = FixedBook();
      s = await openReader(b);
      addTearDown(s.close);
      l = await s.layout(const FixedLayout());
      p = await l.page(0);
    });

    test(
      'oversized adapter results fail before collection traversal',
      () async {
        final box = PageRect(0, 0, 1, 1);
        b.linkOverride = [
          (
            boxes: List.filled(documentLimits.linkBoxes + 1, box),
            target: b.target,
          ),
        ];
        await expectLater(l.links(p), malformed);
        b.linkOverride = List.filled(documentLimits.links + 1, (
          boxes: [box],
          target: b.target,
        ));
        await expectLater(l.links(p), malformed);
        b.custom = List.filled(documentLimits.clusters + 1, (
          start: 0,
          end: 1,
          boxes: [box],
        ));
        await expectLater(l.text(p), malformed);
        b.custom = [
          (start: 0, end: 1, boxes: List.filled(documentLimits.boxes + 1, box)),
        ];
        await expectLater(l.text(p), malformed);
        b.outlineOverride = (
          items: List.filled(2, (depth: 0, label: 'title', target: null)),
          next: null,
        );
        await expectLater(l.outline(limit: 1), malformed);
        b.outlineOverride = (
          items: [(depth: 0, label: 'title', target: FixedTarget(0))],
          next: 2,
        );
        await expectLater(l.outline(), malformed);
        expect(b.renders, 0);
      },
    );

    test('details and cover enforce bounds and survive close', () async {
      final c = s.capabilities;
      expect([
        c.metadata,
        c.cover,
        c.text,
        c.geometry,
        c.outline,
        c.links,
        c.ranges,
        c.search,
      ], everyElement(isTrue));
      final info = await s.metadata;
      b.info.contributors.clear();
      expect(info.contributors, ['Ana', 'B']);
      expect(info.identifiers, ['ID']);
      expect(info.language, 'sr');
      expect(() => info.identifiers.clear(), throwsUnsupportedError);
      b.info = (
        language: 'x' * 1025,
        publisher: null,
        identifiers: [],
        contributors: [],
      );
      await expectLater(s.metadata, malformed);
      final image = await s.cover(maxWidth: 4, maxHeight: 2);
      await expectLater(s.cover(maxWidth: 1, maxHeight: 1), malformed);
      await expectLater(
        s.cover(maxWidth: 1 << 62, maxHeight: 4),
        throwsArgumentError,
      );
      b.image = (width: 2, height: 1, bytes: Uint8List(3));
      await expectLater(s.cover(maxWidth: 2, maxHeight: 2), malformed);
      b.image = null;
      expect(await s.cover(maxWidth: 2, maxHeight: 2), isNull);
      await s.close();
      expect(image!.bytes, [0, 255]);
      await expectLater(s.metadata, throwsStateError);
    });

    test(
      'depth across batches, cursor progress, empty and invalid outlines',
      () async {
        final a = await l.outline(limit: 1);
        expect(a.entries.single.destination, isNull);
        final next = await l.outline(cursor: a.next);
        expect(next.entries.single.depth, 1);
        expect(next.next, isNull);
        expect(next.entries.single.destination!.point, (x: .5, y: .25));
        b.outlineOverride = (items: [], next: null);
        expect((await l.outline()).entries, isEmpty);
        b.outlineOverride = (items: [], next: 0);
        await expectLater(l.outline(), malformed);
        b.outlineOverride = (
          items: [(depth: 2, label: 'skip', target: null)],
          next: null,
        );
        await expectLater(l.outline(cursor: a.next), malformed);
        await expectLater(l.outline(limit: 0), throwsArgumentError);
        final fresh = await s.layout(const FixedLayout());
        await expectLater(fresh.outline(cursor: a.next), throwsStateError);
      },
    );

    test(
      'links use half-open bounds, first hit wins, rejects bad targets',
      () async {
        final links = await l.links(p);
        expect(links.hitTest((x: 1.0, y: 0.0))!.point, (x: .5, y: .25));
        expect(links.hitTest((x: 2.0, y: 0.0))!.point, (x: 0.0, y: 0.0));
        expect(links.hitTest((x: 4.0, y: 0.0)), isNull);
        expect(links.hitTest((x: 0.0, y: 1.0)), isNull);
        b.linkOverride = [];
        expect((await l.links(p)).links, isEmpty);
        for (final target in [
          const FixedTarget(3),
          const FixedTarget(0, point: (x: double.nan, y: 0.0)),
          const PassageTarget('bad'),
        ]) {
          b.linkOverride = [
            (boxes: [PageRect(0, 0, 1, 1)], target: target),
          ];
          await expectLater(l.links(p), invalid);
        }
        b.linkOverride = [
          (boxes: [PageRect(0, 0, 51, 1)], target: const FixedTarget(0)),
        ];
        await expectLater(l.links(p), malformed);
      },
    );

    test(
      'failed layout preserves snapshots, success invalidates them',
      () async {
        final snapshot = await l.text(p);
        final cursor = (await l.search('a', maxPages: 1)).next!;
        b.countOverride = 0;
        await expectLater(
          s.layout(const FixedLayout()),
          failure(DocumentFailure.layout),
        );
        expect(snapshot.text, 'abcd');
        await l.search('a', cursor: cursor);
        b.countOverride = null;
        final fresh = await s.layout(const FixedLayout());
        expect(() => snapshot.text, throwsStateError);
        expect(() => snapshot.clusters, throwsStateError);
        await expectLater(fresh.text(p), throwsStateError);
        await expectLater(fresh.search('a', cursor: cursor), throwsStateError);
        await expectLater(l.links(p), throwsStateError);
      },
    );

    test(
      'synchronous adapter failure is sanitized and releases session',
      () async {
        b.syncError = true;
        await expectLater(
          l.text(p),
          throwsA(
            isA<DocumentException>().having(
              (e) => e.toString(),
              'safe',
              'DocumentException(malformed)',
            ),
          ),
        );
        b.syncError = false;
        expect((await l.text(p)).text, 'abcd');
      },
    );
  });

  for (final fail in [false, true]) {
    test('close drains pending search once, failure=$fail', () async {
      final b = Plain(['book'])..wait = Completer<void>();
      final s = await openReader(b);
      final l = await s.layout(const FixedLayout());
      final active = l.search('book');
      await b.started.future;
      await expectLater(l.page(0), throwsStateError);
      final close = s.close();
      expect(s.close(), same(close));
      expect(b.closes, 0);
      await expectLater(l.search('other'), throwsStateError);
      if (fail) {
        b.wait!.completeError(Exception('private data'));
        await expectLater(active, malformed);
      } else {
        b.wait!.complete();
        expect((await active).hits, hasLength(1));
      }
      await close;
      expect(b.closes, 1);
    });
  }
}
