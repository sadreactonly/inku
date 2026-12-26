import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:ink_documents/ink_documents.dart';
import 'package:ink_mupdf/ink_mupdf.dart';
import 'package:ink_ui/ink.dart';

Future<void> main() async {
  DocumentSession? document;
  try {
    late final Widget viewer;
    try {
      final path =
          Platform.environment['INK_PDF'] ?? 'build/ink_mupdf/Ink sample.pdf';
      document = await DocumentSession.open(
        MuPdfEngine(),
        path,
        documentKey: 'viewer',
      );
      final layout = await document.layout(const FixedLayout());
      viewer = _Viewer(document, layout);
    } on DocumentException catch (e) {
      viewer = Center(
        child: Text(switch (e.failure) {
          DocumentFailure.locked => 'This PDF requires a password.',
          DocumentFailure.unsupported => 'Choose a PDF file.',
          DocumentFailure.unreadable => 'Cannot read the selected file.',
          _ => 'Unable to open this PDF.',
        }),
      );
    } on StateError {
      viewer = const Center(child: Text('Build the PDF bridge first.'));
    }
    await runApp(Scaffold(title: 'PDF viewer', body: viewer));
  } finally {
    await document?.close();
  }
}

class _Viewer extends StatefulWidget {
  const _Viewer(this.document, this.layout);
  final DocumentSession document;
  final DocumentLayout layout;

  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  int index = 0;
  bool busy = false;
  bool failed = false;
  PageRaster? image;
  (int, int)? viewport;

  void _request(int width, int height) {
    if (viewport == (width, height)) return;
    viewport = (width, height);
    if (!busy) {
      busy = true;
      scheduleMicrotask(_render);
    }
  }

  Future<void> _render() async {
    if (!mounted) return;
    final size = viewport!;
    final (width, height) = size;
    PageRaster? result;
    try {
      final page = await widget.layout.page(index);
      if (!mounted) return;
      final bounds = page.bounds;
      final scale = min(width / bounds.width, height / bounds.height);
      result = await widget.document.render(
        page,
        width: max(1, (bounds.width * scale).round()),
        height: max(1, (bounds.height * scale).round()),
      );
    } on DocumentException {
      result = null;
    }
    if (!mounted) return;
    if (viewport != size) {
      scheduleMicrotask(_render);
      return;
    }
    setState(() {
      image = result;
      failed = result == null;
      busy = false;
    });
  }

  void _turn(int delta) {
    if (busy) return;
    index += delta;
    busy = true;
    unawaited(_render());
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.layout.pageCount;
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (_, limits) {
              _request(limits.maxWidth, limits.maxHeight);
              final raster = image;
              return Center(
                child: raster == null
                    ? Text(
                        failed ? 'Unable to render this page.' : 'Opening PDF…',
                      )
                    : Image.grayscale(
                        raster.bytes,
                        sourceWidth: raster.width,
                        sourceHeight: raster.height,
                        width: raster.width,
                        height: raster.height,
                      ),
              );
            },
          ),
        ),
        SizedBox(
          height: 112,
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: index == 0 ? null : () => _turn(-1),
                  child: const Text('Previous'),
                ),
              ),
              Expanded(child: Center(child: Text('${index + 1} / $count'))),
              Expanded(
                child: OutlinedButton(
                  onPressed: index + 1 >= count ? null : () => _turn(1),
                  child: const Text('Next'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
