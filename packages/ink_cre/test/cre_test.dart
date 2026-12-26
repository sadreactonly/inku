import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ink_cre/ink_cre.dart';
import 'package:ink_documents/ink_documents.dart';
import 'package:test/test.dart' hide contains;

import '../tool/check.dart' show contains;
import 'worker_checks.dart';
import 'feature_checks.dart';

final root = Directory.current.path.endsWith('/ink_cre') ? '../..' : '.';
final out = '$root/build/ink_cre';
final library = '$out/host/libink_cre.dylib';
final font = '$out/Roboto-Regular.ttf';
final book = '$out/book.epub';
final engine = CreEngine(libraryPath: library, fontPath: font);
final normal = ReflowLayout(width: 480, height: 610, fontSize: 22);
Future<DocumentSession> open({
  String key = 'journal',
  String? path,
  DocumentEngine? adapter,
}) => DocumentSession.open(adapter ?? engine, path ?? book, documentKey: key);

Matcher fails(DocumentFailure reason) => throwsA(
  isA<DocumentException>().having((e) => e.failure, 'failure', reason),
);

void main() {
  // CRE singleton tests must share a suite to avoid competing for one bridge.
  workerChecks(out);
  featureChecks(out);
  setUpAll(() {
    if (![library, font, book].every((path) => File(path).existsSync())) {
      fail(
        'Build the test bridge first with sh packages/ink_cre/native/build.sh host from the checkout root',
      );
    }
  });

  test('open failures are typed and partial opens release resources', () async {
    await expectLater(
      open(
        adapter: CreEngine(libraryPath: '$out/missing', fontPath: font),
      ),
      fails(DocumentFailure.unsupported),
    );
    await expectLater(
      open(path: '$out/missing.epub'),
      fails(DocumentFailure.unreadable),
    );
    await expectLater(
      open(path: '$out/book.pdf'),
      fails(DocumentFailure.unsupported),
    );
    await expectLater(
      open(
        adapter: CreEngine(libraryPath: library, fontPath: '$out/missing.ttf'),
      ),
      fails(DocumentFailure.unsupported),
    );
    final dir = Directory(out).createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final bad = File('${dir.path}/bad.epub')..writeAsStringSync('PK broken');
    await expectLater(open(path: bad.path), fails(DocumentFailure.malformed));
    final s = await open();
    addTearDown(s.close);
    expect(s.title, 'Field Journal');
    expect(s.author, 'Ink Studio');
    expect(s.kind, LayoutKind.reflowable);
    await expectLater(open(), fails(DocumentFailure.unsupported));
  });

  test('A B A, clipped pixels, scaling, bounds and owned output', () async {
    final s = await open();
    addTearDown(s.close);
    final layout = await s.layout(normal);
    final a = await layout.page(0);
    final b = await layout.page(1);
    await layout.page(layout.pageCount - 1);
    await expectLater(layout.page(-1), throwsRangeError);
    await expectLater(layout.page(layout.pageCount), throwsRangeError);
    Future<Uint8List> render(DocumentPage p) async =>
        (await s.render(p, width: 480, height: 610)).bytes;
    final bytes = await render(a);
    final retained = Uint8List.fromList(bytes);
    expect(bytes, containsAll([0, 255]));
    expect(await render(b), isNot(equals(bytes)));
    expect(await render(a), equals(bytes));
    for (final (width, height) in [(179, 171), (93, 213)]) {
      final crop = await s.render(
        a,
        source: PageRect(51, 101, 230, 272),
        width: width,
        height: height,
      );
      final expected = Uint8List.fromList([
        for (var y = 0; y < height; y++)
          for (var x = 0; x < width; x++)
            bytes[(101 + ((y + .5) * 171 / height).floor()) * 480 +
                51 +
                ((x + .5) * 179 / width).floor()],
      ]);
      expect(crop.bytes, equals(expected));
    }
    await expectLater(s.render(a, width: 0, height: 610), throwsArgumentError);
    await expectLater(
      s.render(a, width: s.maxPixels, height: 2),
      throwsArgumentError,
    );
    await expectLater(
      s.render(a, width: 5, height: 5, source: PageRect(0, 0, 481, 610)),
      throwsArgumentError,
    );
    await expectLater(
      s.layout(ReflowLayout(width: 10, height: 610, fontSize: 22)),
      fails(DocumentFailure.layout),
    );
    expect(await render(a), equals(retained));
    await s.layout(normal);
    await expectLater(render(a), throwsStateError);
    await s.close();
    expect(bytes, equals(retained));
  });

  test(
    'session drains active work and rejects overlap, foreign and closed pages',
    () async {
      final s = await open();
      addTearDown(s.close);
      final l = await s.layout(normal);
      final a = await l.page(0);
      final pending = s.render(a, width: 480, height: 610);
      final overlap = expectLater(l.page(1), throwsStateError);
      final closing = s.close();
      expect(s.close(), same(closing));
      await overlap;
      expect((await pending).bytes.length, 480 * 610);
      await closing;
      await expectLater(s.layout(normal), throwsStateError);
      final other = await open();
      addTearDown(other.close);
      await other.layout(normal);
      await expectLater(other.capture(a), throwsStateError);
    },
  );

  test(
    'late passage and chapter boundary survive reflow and JSON reopening',
    () async {
      final s = await open();
      addTearDown(s.close);
      final l = await s.layout(normal);
      final index = l.pageCount * 3 ~/ 4;
      expect(contains(library, index, 'Harbour048'), isTrue);
      final location = await s.capture(await l.page(index));
      final boundary = List.generate(
        l.pageCount,
        (i) => i,
      ).firstWhere((i) => contains(library, i, 'Harbour000'));
      final chapter = await s.capture(await l.page(boundary));
      await s.close();
      final reopened = await open();
      addTearDown(reopened.close);
      final restored = DocumentLocation.fromJson(
        jsonDecode(jsonEncode(location)),
      );
      for (final (width, size) in [(480, 30), (360, 30), (480, 22)]) {
        final layout = await reopened.layout(
          ReflowLayout(width: width, height: 610, fontSize: size.toDouble()),
        );
        final page = await layout.resolve(restored);
        expect(contains(library, page.index, 'Harbour048'), isTrue);
        expect(page.index, size == 22 ? equals(index) : isNot(index));
        expect(
          layout.pageCount,
          size == 22 ? equals(l.pageCount) : isNot(l.pageCount),
        );
        final start = await layout.resolve(chapter);
        expect(contains(library, start.index, 'Harbour000'), isTrue);
        for (final bad in [
          '/missing',
          '/body[1]',
          '/body[1]/DocFragment[2]',
          '/body[1]/DocFragment[2]/body[1]/p[49]/text()[1]',
          '/bad\x00path',
          '/body[99999999999]',
          '/body[1]/p[999]',
        ]) {
          final damaged = DocumentLocation.fromJson({
            ...restored.toJson(),
            'payload': {'anchor': bad},
          });
          await expectLater(
            layout.resolve(damaged),
            fails(DocumentFailure.invalidLocation),
          );
        }
      }
      await reopened.close();
      final other = await open(
        key: 'another-revision',
        path: '$out/other.epub',
      );
      addTearDown(other.close);
      await expectLater(
        (await other.layout(normal)).resolve(restored),
        fails(DocumentFailure.invalidLocation),
      );
    },
  );
}
