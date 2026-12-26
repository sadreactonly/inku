import 'dart:convert';

import 'package:ink_documents/ink_documents.dart';
import 'package:test/test.dart';
import 'fixtures.dart';

void main() {
  test(
    'passage survives reopen, reflow and return without page-start drift',
    () async {
      final engine = FixtureEngine(LayoutKind.reflowable);
      final first = await DocumentSession.open(
        engine,
        'book',
        documentKey: 'one',
      );
      final small = await first.layout(engine.options());
      expect(small.pageCount, 4);
      final anchor = await first.capture(await small.page(3));
      final boundary = await first.capture(await small.page(2));
      await first.close();

      final saved = DocumentLocation.fromJson(jsonDecode(jsonEncode(anchor)));
      final session = await DocumentSession.open(
        engine,
        'book',
        documentKey: 'one',
      );
      addTearDown(session.close);
      final large = await session.layout(engine.options(20));
      expect(large.pageCount, 6);
      expect((await large.resolve(boundary)).index, 3);
      final passage = await large.resolve(saved);
      expect(passage.index, 4);
      final rounded = await session.capture(passage);
      await expectLater(
        session.capture(passage, point: (x: 0, y: 0)),
        throwsArgumentError,
      );
      final again = await session.layout(engine.options());
      expect((await again.resolve(rounded)).index, 2);
      expect((await again.resolve(saved)).index, 3);
      expect((await again.resolve(boundary)).index, 2);
    },
  );

  test(
    'decode rejects unknown versions, invalid identity and corrupt payloads',
    () {
      final valid = {
        'version': 1,
        'adapter': 'example',
        'document': 'one',
        'payload': {'anchor': 'start'},
      };
      for (final bad in [
        null,
        [],
        {},
        {...valid, 'version': 2},
        {...valid, 'version': 1.0},
        {...valid, 'adapter': ''},
        {...valid, 'document': ' '},
        for (final payload in [
          null,
          'text',
          {},
          {'anchor': ' '},
          {'anchor': 42},
          {'anchor': 'start', 'page': 0, 'x': 0, 'y': 0},
          {'page': -1, 'x': 0, 'y': 0},
          {'page': 1, 'x': double.nan, 'y': 0},
          {'page': 1, 'x': 0, 'y': 1.01},
          {'page': 0, 'x': 0},
        ])
          {...valid, 'payload': payload},
      ]) {
        expect(
          () => DocumentLocation.fromJson(bad),
          throwsA(
            isA<DocumentException>().having(
              (e) => e.failure,
              'failure',
              DocumentFailure.invalidLocation,
            ),
          ),
        );
      }
    },
  );

  test('invalid typography and rectangle inputs fail at construction', () {
    for (final v in [0.0, -1.0, double.infinity, double.nan]) {
      expect(
        () => ReflowLayout(width: 10, height: 20, fontSize: v),
        throwsArgumentError,
      );
      expect(() => PageRect(0, 0, 1, v), throwsArgumentError);
    }
    expect(
      () => ReflowLayout(width: 0, height: 10, fontSize: 12),
      throwsArgumentError,
    );
    expect(() => PageRect(-1, 0, 2, 2), throwsArgumentError);
    expect(() => PageRect(2, 0, 1, 2), throwsArgumentError);
  });

  group('fixed pages', () {
    late FixtureEngine engine;
    late DocumentSession session;
    late DocumentLayout layout;
    late DocumentPage page;
    setUp(() async {
      engine = FixtureEngine(LayoutKind.fixed);
      session = await DocumentSession.open(engine, 'file', documentKey: 'book');
      addTearDown(session.close);
      layout = await session.layout(const FixedLayout());
      page = await layout.page(0);
    });

    test('exact packed pixels survive cropping, scaling and close', () async {
      final full = await session.render(page, width: 4, height: 3);
      final crop = await session.render(
        page,
        source: PageRect(1, 1, 4, 3),
        width: 6,
        height: 2,
      );
      expect(crop.bytes, [11, 11, 12, 12, 13, 13, 21, 21, 22, 22, 23, 23]);
      expect(crop.region.toPixels((x: 1, y: 1)), (x: 0, y: 0));
      expect(crop.region.toPixels((x: 4, y: 3)), (x: 6, y: 2));
      expect(crop.region.toPage((x: 6, y: 2)), (x: 4, y: 3));
      const p = (x: 2.25, y: 1.5);
      expect(crop.region.toPixels(p), (x: 2.5, y: .5));
      expect(crop.region.toPage(crop.region.toPixels(p)), p);
      expect(() => crop.region.toPixels((x: 0, y: 1)), throwsArgumentError);
      expect(
        () => crop.region.toPage((x: double.nan, y: 0)),
        throwsArgumentError,
      );
      await session.close();
      expect(full.bytes, [0, 1, 2, 3, 10, 11, 12, 13, 20, 21, 22, 23]);
      expect(full.width, 4);
      expect(full.height, 3);
    });

    test(
      'normalized point survives reopen and zoom with intrinsic page bounds',
      () async {
        expect((await session.capture(page)).point, (x: 0, y: 0));
        final second = await layout.page(1);
        const point = (x: .5, y: .75);
        final saved = jsonEncode(await session.capture(second, point: point));
        await session.close();
        final reopened = await DocumentSession.open(
          engine,
          'file',
          documentKey: 'book',
        );
        addTearDown(reopened.close);
        final pages = await reopened.layout(const FixedLayout());
        final location = DocumentLocation.fromJson(jsonDecode(saved));
        final current = await pages.resolve(location);
        expect(current.index, 1);
        expect(location.point, point);
        expect(current.bounds.width, 3);
        expect(current.bounds.height, 5);
        final normal = await reopened.render(current, width: 3, height: 5);
        final zoom = await reopened.render(current, width: 6, height: 10);
        final position = (
          x: location.point!.x * current.bounds.width,
          y: location.point!.y * current.bounds.height,
        );
        expect(normal.region.toPixels(position), (x: 1.5, y: 3.75));
        expect(zoom.region.toPixels(position), (x: 3, y: 7.5));
        expect(pages.pageCount, 2);
        expect((await pages.page(1)).bounds.width, 3);
      },
    );

    test(
      'validates region and budget before allocation and checks adapter output',
      () async {
        await expectLater(
          session.capture(page, point: (x: -.1, y: 0)),
          throwsArgumentError,
        );
        for (final (w, h) in [
          (0, 2),
          (1, -1),
          (1025, 1),
          (0x7fffffffffffffff, 2),
        ]) {
          await expectLater(
            session.render(page, width: w, height: h),
            throwsArgumentError,
          );
        }
        await expectLater(
          session.render(
            page,
            source: PageRect(1, 1, 5, 2),
            width: 2,
            height: 2,
          ),
          throwsArgumentError,
        );
        expect(engine.last.renders, 0);
        expect(
          (await session.render(page, width: 32, height: 32)).bytes,
          hasLength(1024),
        );
        engine.last.badBytes = true;
        await expectLater(
          session.render(page, width: 2, height: 3),
          throwsA(
            isA<DocumentException>().having(
              (e) => e.failure,
              'failure',
              DocumentFailure.rendering,
            ),
          ),
        );
        engine.last.badBounds = true;
        await expectLater(
          layout.page(0),
          throwsA(
            isA<DocumentException>().having(
              (e) => e.failure,
              'failure',
              DocumentFailure.layout,
            ),
          ),
        );
      },
    );
  });
}
