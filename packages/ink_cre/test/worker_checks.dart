import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ink_cre/ink_cre.dart';
import 'package:ink_documents/ink_documents.dart';
import 'package:test/test.dart';

void workerChecks(String root) {
  final out = Directory(root).absolute;
  final library = '${out.path}/host/libink_cre.dylib';
  final path = '${out.path}/book.epub';
  final engine = CreEngine(
    libraryPath: library,
    fontPath: '${out.path}/Roboto-Regular.ttf',
  );
  Future<DocumentSession> open([DocumentEngine? adapter]) =>
      DocumentSession.open(adapter ?? engine, path, documentKey: 'journal');

  const dimensions = (width: 480, height: 610);
  final options = ReflowLayout(
    width: dimensions.width,
    height: dimensions.height,
    fontSize: 22,
  );

  test(
    'caller processes events and close drains native page extraction',
    () async {
      final bridge = DynamicLibrary.open(library);
      final arm = bridge.lookupFunction<Void Function(), void Function()>(
        'cre_test_pause_text',
      );
      final waiting = bridge.lookupFunction<Int32 Function(), int Function()>(
        'cre_test_text_waiting',
      );
      final release = bridge.lookupFunction<Void Function(), void Function()>(
        'cre_test_resume_text',
      );

      final session = await open();
      addTearDown(session.close);
      final layout = await session.layout(options);
      final page = await layout.page(0);
      arm();
      try {
        final pending = layout.text(page);
        final observed = Completer<bool>();
        final timer = Timer.periodic(const Duration(milliseconds: 1), (_) {
          if (waiting() != 0 && !observed.isCompleted) observed.complete(true);
        });
        late final Future<void> close;
        try {
          expect(
            await observed.future.timeout(
              const Duration(seconds: 3),
              onTimeout: () => false,
            ),
            isTrue,
            reason:
                'The caller must observe the native wait from its own event loop',
          );
          close = session.close();
          expect(session.close(), same(close));
          final completed = Completer<void>();
          unawaited(close.then((_) => completed.complete()));
          await expectLater(layout.page(0), throwsStateError);
          expect(completed.isCompleted, isFalse);
        } finally {
          timer.cancel();
        }
        release();
        expect((await pending).page, same(page));
        await close;
      } finally {
        release();
      }
      final replay = await open();
      addTearDown(replay.close);
      expect((await replay.layout(options)).pageCount, layout.pageCount);
    },
  );

  test(
    'loader failures are sanitized and leave the next worker reusable',
    () async {
      // libSystem loads successfully from the macOS shared cache. It lacks
      // CRE symbols and exercises the ABI check independently of dlopen.
      for (final candidate in [
        '${out.path}/private-book-library.dylib',
        '/usr/lib/libSystem.B.dylib',
        if (Platform.environment['INK_CRE_V1_LIBRARY'] case final String old)
          old,
      ]) {
        final incompatible = CreEngine(
          libraryPath: candidate,
          fontPath: '${out.path}/Roboto-Regular.ttf',
        );
        await expectLater(
          open(incompatible),
          throwsA(
            isA<DocumentException>()
                .having(
                  (e) => e.failure,
                  'failure',
                  DocumentFailure.unsupported,
                )
                .having(
                  (e) => e.toString(),
                  'safe description',
                  'DocumentException(unsupported)',
                ),
          ),
        );
      }
      final replay = await open();
      addTearDown(replay.close);
      expect(replay.capabilities.text, isTrue);
    },
  );
}
