import 'package:test/test.dart';
import '../example/preferences.dart' as example;

void main() {
  test(
    'reopen and thumbnail eviction preserve preferences and reading position',
    example.main,
  );
}
