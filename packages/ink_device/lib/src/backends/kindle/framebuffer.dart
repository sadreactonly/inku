import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:ink_device/ink_device.dart';

final _libc = DynamicLibrary.process();
final _open = _libc
    .lookupFunction<
      Int32 Function(Pointer<Utf8>, Int32),
      int Function(Pointer<Utf8>, int)
    >('open');
final _close = _libc.lookupFunction<Int32 Function(Int32), int Function(int)>(
  'close',
);
final _ioctl = _libc
    .lookupFunction<
      Int32 Function(Int32, UnsignedLong, VarArgs<(Pointer<Uint32>,)>),
      int Function(int, int, Pointer<Uint32>)
    >('ioctl');
final _errno = _libc
    .lookupFunction<Pointer<Int32> Function(), Pointer<Int32> Function()>(
      '__errno_location',
    );

DisplayInfo? readFramebuffer(String path, {int? dpi}) {
  if (!Platform.isLinux) return null;
  return using((arena) {
    final fd = _open(path.toNativeUtf8(allocator: arena), 0); // O_RDONLY
    if (fd < 0) {
      final code = _errno().value;
      if (code == 2) return null;
      throw DeviceException(
        code == 13 || code == 1
            ? DeviceFailure.accessDenied
            : DeviceFailure.unavailable,
        'open framebuffer',
      );
    }
    try {
      // Linux fb_var_screeninfo is 40 u32s. xres/yres precede virtual dimensions.
      final fields = arena<Uint32>(40);
      const getVariableScreenInfo = 0x4600;
      if (_ioctl(fd, getVariableScreenInfo, fields) < 0) {
        throw const DeviceException(
          DeviceFailure.unavailable,
          'read framebuffer',
        );
      }
      if (fields[0] == 0 || fields[1] == 0) {
        throw const DeviceException(
          DeviceFailure.invalidData,
          'display dimensions',
        );
      }
      return DisplayInfo(
        width: fields[0],
        height: fields[1],
        dpi: dpi,
        bitsPerPixel: fields[6],
      );
    } finally {
      _close(fd);
    }
  });
}
