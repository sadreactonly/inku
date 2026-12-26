import 'package:ink_mupdf/ink_mupdf.dart';
import 'package:test/test.dart';

void main() {
  test('missing bridge gives setup instructions without exposing paths', () {
    expect(
      () => MuPdfEngine(libraryPath: '/missing/private/libink_mupdf.so'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(contains('build.sh'), isNot(contains('private'))),
        ),
      ),
    );
  });
}
