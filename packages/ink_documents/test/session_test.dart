import 'dart:async';
import 'dart:convert';
import 'package:ink_documents/ink_documents.dart';
import 'package:test/test.dart';
import 'fixtures.dart';

Matcher failure(DocumentFailure category) => throwsA(
  isA<DocumentException>()
      .having((e) => e.failure, 'failure', category)
      .having((e) => e.toString(), 'message', isNot(contains('private'))),
);

Future<DocumentSession> open(DocumentEngine engine, [String path = 'book']) =>
    DocumentSession.open(engine, path, documentKey: 'id');

DocumentLocation restore(DocumentLocation location) =>
    DocumentLocation.fromJson(jsonDecode(jsonEncode(location)));

void main() {
  for (final kind in LayoutKind.values) {
    group(kind.name, () {
      late FixtureEngine engine;
      setUp(() => engine = FixtureEngine(kind));

      test(
        'failed open releases resources and sanitizes diagnostics',
        () async {
          await expectLater(
            open(engine, 'private'),
            failure(DocumentFailure.unreadable),
          );
          await expectLater(
            open(engine, 'locked'),
            failure(DocumentFailure.locked),
          );
          await expectLater(
            open(engine, 'badLimit'),
            failure(DocumentFailure.unsupported),
          );
          await expectLater(
            open(engine, 'dual'),
            failure(DocumentFailure.unsupported),
          );
          expect(engine.opened.map((b) => b.closes), [1, 1, 1, 1]);
          await expectLater(open(engine, ''), throwsArgumentError);
          await expectLater(
            DocumentSession.open(engine, 'book', documentKey: ' '),
            throwsArgumentError,
          );
          expect(engine.opened, hasLength(4));
        },
      );

      test(
        'one reader navigates, renders, saves, reopens and resumes',
        () async {
          final options = engine.options();
          final session = await open(engine);
          late DocumentLocation saved;
          try {
            expect(session.kind, kind);
            expect(session.title, 'Test book');
            expect(session.author, isNull);
            final layout = await session.layout(options);
            expect(layout.pageCount, greaterThan(1));
            await expectLater(layout.page(-1), throwsRangeError);
            await expectLater(layout.page(layout.pageCount), throwsRangeError);
            final first = await layout.page(0);
            expect(first.index, 0);
            final last = await layout.page(layout.pageCount - 1);
            expect(last.index, layout.pageCount - 1);
            saved = await session.capture(last);
            final raster = await session.render(last, width: 4, height: 3);
            expect(raster.bytes, hasLength(12));
          } finally {
            await session.close();
          }
          final reopened = await open(engine);
          addTearDown(reopened.close);
          final current = await reopened.layout(options);
          final page = await current.resolve(restore(saved));
          expect(page.index, current.pageCount - 1);
          expect(
            (await reopened.render(page, width: 4, height: 3)).bytes,
            hasLength(12),
          );
        },
      );

      for (final fails in [false, true]) {
        test('close drains active render once (failure=$fails)', () async {
          final session = await open(engine);
          final layout = await session.layout(engine.options());
          final page = await layout.page(0);
          final backend = engine.last;
          final gate = backend.gate = Completer<void>();
          final render = session.render(page, width: 2, height: 2);
          await backend.started.future;
          await expectLater(session.layout(engine.options()), throwsStateError);
          await expectLater(layout.page(0), throwsStateError);
          final closing = session.close();
          expect(session.close(), same(closing));
          await expectLater(session.capture(page), throwsStateError);
          expect(backend.closes, 0);
          if (fails) {
            final check = expectLater(
              render,
              failure(DocumentFailure.rendering),
            );
            gate.completeError(Exception('private render error'));
            await check;
          } else {
            gate.complete();
            expect((await render).bytes, hasLength(4));
          }
          await closing;
          await session.close();
          expect(backend.closes, 1);
          await expectLater(
            session.render(page, width: 2, height: 2),
            throwsStateError,
          );
          await expectLater(session.layout(engine.options()), throwsStateError);
        });
      }

      test('failed close is terminal and shared', () async {
        final session = await open(engine);
        engine.last.failClose = true;
        final closing = session.close();
        await expectLater(closing, failure(DocumentFailure.close));
        expect(session.close(), same(closing));
        expect(engine.last.closes, 1);
        await expectLater(session.layout(engine.options()), throwsStateError);
      });

      test('layout checks kind, count, ownership and lifetime', () async {
        final a = await open(engine);
        addTearDown(a.close);
        final backend = engine.last;
        final b = await open(engine);
        addTearDown(b.close);
        final other = FixtureEngine(
          LayoutKind.values.firstWhere((k) => k != kind),
        );
        await expectLater(a.layout(other.options()), throwsArgumentError);
        final old = await a.layout(engine.options());
        final page = await old.page(0);
        final saved = await a.capture(page);
        await b.layout(engine.options());
        await expectLater(b.capture(page), throwsStateError);
        await expectLater(
          b.render(page, width: 1, height: 1),
          throwsStateError,
        );
        backend.countOverride = 0;
        await expectLater(
          a.layout(engine.options()),
          failure(DocumentFailure.layout),
        );
        expect((await old.page(0)).index, 0);
        backend.countOverride = null;
        await a.layout(engine.options());
        await expectLater(old.page(0), throwsStateError);
        await expectLater(old.resolve(saved), throwsStateError);
        await expectLater(a.capture(page), throwsStateError);
        await expectLater(
          a.render(page, width: 1, height: 1),
          throwsStateError,
        );
      });

      test('rejects foreign, missing and incompatible locations', () async {
        final session = await open(engine);
        addTearDown(session.close);
        final layout = await session.layout(engine.options());
        final json = (await session.capture(await layout.page(0))).toJson();
        for (final patch in [
          {'document': 'other'},
          {'adapter': 'other'},
          {
            'payload': {'anchor': 'missing'},
          },
          {
            'payload': {'page': 999, 'x': 0, 'y': 0},
          },
        ]) {
          await expectLater(
            layout.resolve(DocumentLocation.fromJson({...json, ...patch})),
            failure(DocumentFailure.invalidLocation),
          );
        }
      });
    });
  }
}
