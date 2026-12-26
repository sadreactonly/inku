import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ink_documents/ink_documents.dart';
import 'package:ink_mupdf/ink_mupdf.dart';
import 'package:test/test.dart';

const _root = 'build/ink_mupdf';
const _library = '$_root/mac/libink_mupdf.dylib';
const _sample = '$_root/Ink sample.pdf';

final class _Hooks {
  _Hooks(DynamicLibrary library)
    : pause = library.lookupFunction<Void Function(Int32), void Function(int)>(
        'ink_pdf_test_pause',
      ),
      waiting = library.lookupFunction<Int32 Function(), int Function()>(
        'ink_pdf_test_waiting',
      ),
      resume = library.lookupFunction<Void Function(), void Function()>(
        'ink_pdf_test_resume',
      ),
      count = library.lookupFunction<Int32 Function(Int32), int Function(int)>(
        'ink_pdf_test_count',
      );

  final void Function(int) pause;
  final int Function() waiting;
  final void Function() resume;
  final int Function(int) count;

  Future<void> observePause() async {
    final watch = Stopwatch()..start();
    while (waiting() == 0 && watch.elapsed < const Duration(seconds: 3)) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(
      waiting(),
      isNot(0),
      reason: 'The caller event loop can run while the bridge is paused.',
    );
  }
}

Matcher _failure(DocumentFailure failure) => throwsA(
  isA<DocumentException>().having((e) => e.failure, 'failure', failure),
);

void main() {
  late Directory temp;
  late String library;
  late MuPdfEngine engine;
  late _Hooks hooks;

  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('ink-mupdf-worker-');
    addTearDown(() => temp.deleteSync(recursive: true));
    // Use separate native globals from other integration suites.
    library = '${temp.path}/libink_mupdf.dylib';
    File(_library).copySync(library);
    engine = MuPdfEngine(libraryPath: library);
    final bridge = DynamicLibrary.open(library);
    addTearDown(bridge.close);
    hooks = _Hooks(bridge);
  });

  test('constructor rejects missing, incomplete and old ABI libraries', () {
    final unavailable = throwsA(
      isA<StateError>().having(
        (error) => error.message,
        'message',
        allOf(contains('build.sh'), isNot(contains('private'))),
      ),
    );
    expect(
      () => MuPdfEngine(libraryPath: '${temp.path}/private-missing.dylib'),
      unavailable,
    );
    expect(
      () => MuPdfEngine(libraryPath: '/usr/lib/libSystem.B.dylib'),
      unavailable,
    );
    if (Platform.environment['INK_MUPDF_V1_LIBRARY'] case final String old) {
      expect(
        () => MuPdfEngine(libraryPath: old),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('Incompatible ink_mupdf ABI'),
          ),
        ),
      );
    }
  });

  test(
    'worker startup failure completes and the same engine can retry',
    () async {
      final startup = File('${temp.path}/startup.dylib');
      File(_library).copySync(startup.path);
      final retry = MuPdfEngine(libraryPath: startup.path);
      startup.deleteSync();
      await expectLater(
        retry.open(_sample).timeout(const Duration(seconds: 5)),
        _failure(DocumentFailure.unsupported),
      );
      File(_library).copySync(startup.path);
      final backend = await retry.open(_sample);
      try {
        expect(await backend.layout(const FixedLayout()), 2);
      } finally {
        await backend.close();
      }
    },
  );

  test('native open failure leaves no outstanding resources', () async {
    expect(hooks.count(-1), 0);
    for (final name in ['invalid.pdf', 'locked.pdf', 'other.txt']) {
      await expectLater(
        engine.open('$_root/$name'),
        throwsA(isA<DocumentException>()),
      );
      expect(hooks.count(-1), 0, reason: name);
    }
  });

  for (final (op, name) in [(0, 'rendering'), (5, 'extraction')]) {
    test('close drains pending native $name while caller events run', () async {
      final session = await DocumentSession.open(
        engine,
        _sample,
        documentKey: 'worker',
      );
      addTearDown(session.close);
      final layout = await session.layout(const FixedLayout());
      final page = await layout.page(0);
      final initial = await session.render(page, width: 200, height: 300);
      final backend = await engine.open(_sample);
      addTearDown(backend.close);
      final before = hooks.count(op);

      hooks.pause(op);
      try {
        final pending = op == 0
            ? backend.render(0, initial.region)
            : (backend as TextBackend).text(0, documentLimits);
        await hooks.observePause();
        await expectLater(backend.bounds(1), throwsStateError);
        final close = backend.close();
        expect(backend.close(), same(close));
        var closed = false;
        unawaited(close.then((_) => closed = true));
        await expectLater(
          backend.layout(const FixedLayout()),
          throwsStateError,
        );
        expect(closed, isFalse);

        // A different document can make progress during the native wait.
        final second = await layout.page(1);
        expect(second.bounds.width, 320);

        hooks.resume();
        final retained = await pending;
        await close;
        expect(closed, isTrue);
        expect(hooks.count(op), before + 1);
        expect(hooks.count(-1), 1);
        if (op == 0) {
          expect(retained, initial.bytes);
        } else {
          expect(retained, isA<TextData>());
          expect((retained as TextData).text, isA<String>());
        }
        await session.close();
        expect(hooks.count(-1), 0);
      } finally {
        hooks.resume();
      }
    });
  }
}
