/// Engine-independent reading sessions and adapter contracts.
library;

import 'dart:async';
import 'dart:typed_data';

part 'src/geometry.dart';
part 'src/location.dart';
part 'src/session.dart';
part 'src/features.dart';
part 'src/text.dart';
part 'src/search.dart';
part 'src/ranges.dart';

enum DocumentFailure {
  unsupported,
  unreadable,
  malformed,
  locked,
  invalidLocation,
  layout,
  rendering,
  close,
}

final class DocumentException implements Exception {
  const DocumentException(this.failure);
  final DocumentFailure failure;

  @override
  String toString() => 'DocumentException(${failure.name})';
}

enum LayoutKind { fixed, reflowable }

sealed class LayoutOptions {
  const LayoutOptions();
  LayoutKind get kind;
}

final class FixedLayout extends LayoutOptions {
  const FixedLayout();
  @override
  LayoutKind get kind => LayoutKind.fixed;
}

final class ReflowLayout extends LayoutOptions {
  ReflowLayout({
    required this.width,
    required this.height,
    required this.fontSize,
  }) {
    if (width <= 0 || height <= 0 || !fontSize.isFinite || fontSize <= 0) {
      throw ArgumentError(
        'Expected positive content and font dimensions in pixels',
      );
    }
  }

  final int width, height;
  final double fontSize;
  @override
  LayoutKind get kind => LayoutKind.reflowable;
}

/// Return a fresh backend for each open. Release partial resources on failure.
/// Translate engine errors to [DocumentException] before crossing this boundary.
abstract interface class DocumentEngine {
  /// Stable identifier for the adapter's locator format.
  String get namespace;
  Future<DocumentBackend> open(String path);
}

/// Fixed-layout adapters implement this directly. For books use [ReflowBackend].
/// Metadata and the positive per-render pixel limit are constant for a session.
abstract interface class DocumentBackend {
  String? get title;
  String? get author;
  int get maxPixels;

  /// Return a positive page count. Preserve the previous layout on failure.
  Future<int> layout(LayoutOptions options);

  /// Return rotation-normalized page bounds, starting at (0, 0).
  Future<PageRect> bounds(int index);

  /// Transfer ownership of exactly width * height Gray8 bytes. Never reuse
  /// their storage. Rasterize only the requested region at destination size.
  Future<Uint8List> render(int index, RenderRegion region);
  Future<void> close();
}

abstract interface class ReflowBackend implements DocumentBackend {
  /// Stable, nonblank passage identifier independent of page breaks.
  Future<String> pageStart(int index);

  /// Validate this untrusted locator. Return null for a missing passage.
  Future<int?> locate(String anchor);
}
