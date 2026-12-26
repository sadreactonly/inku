import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

void main() {
  print('Dart ${Platform.version}');
  print('ABI: ${Abi.current()}');
  print('OS: ${Platform.operatingSystemVersion}');
  final library = DynamicLibrary.open('./libink.so');
  final version = library
      .lookupFunction<Pointer<Utf8> Function(), Pointer<Utf8> Function()>(
        'fbink_version',
      );
  print('FBInk ${version().toDartString()}');
  final showText = library
      .lookupFunction<
        Int32 Function(Pointer<Utf8>),
        int Function(Pointer<Utf8>)
      >('ink_show_text');
  final message = 'Hello from Dart!'.toNativeUtf8();
  try {
    final result = showText(message);
    if (result != 0) {
      stderr.writeln('FBInk display failed: $result');
      exitCode = 1;
      return;
    }
  } finally {
    malloc.free(message);
  }
  print('DART_PROBE_OK');
}
