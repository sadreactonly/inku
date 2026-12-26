import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../../../packages/ink_ui/example/bookshelf_data.dart';

class Covers with ShelfData {
  final images = <ui.Image>[];
  Future<void> load() async {
    for (int i = 0; i < ShelfData.books.length; i++) {
      final pixels = cover(i);
      final rgba = Uint32List(pixels.length);
      for (int j = 0; j < pixels.length; j++) {
        rgba[j] = 0xff000000 | pixels[j] * 0x010101;
      }
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        rgba.buffer.asUint8List(),
        ShelfData.width,
        ShelfData.height,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      images.add(await done.future);
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final covers = Covers();
  await covers.load();
  runApp(
    Directionality(textDirection: TextDirection.ltr, child: Shelf(covers)),
  );
}

class Shelf extends StatefulWidget {
  const Shelf(this.covers, {super.key});
  final Covers covers;
  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  final scroll = ScrollController();
  static const black = Color(0xff000000);
  static final books = ShelfData.books;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Widget label(String text, [double size = 48, Color color = black]) => Text(
    text,
    maxLines: 1,
    style: TextStyle(
      fontFamily: 'Roboto',
      fontSize: size,
      height: 1,
      color: color,
    ),
  );
  Widget button(String text, VoidCallback action) => GestureDetector(
    onTap: action,
    behavior: HitTestBehavior.opaque,
    child: Container(
      width: 320,
      height: 144,
      alignment: Alignment.center,
      decoration: BoxDecoration(border: Border.all(width: 5)),
      child: label(text),
    ),
  );
  Widget book(BuildContext c, int i) {
    final j = i % books.length;
    return Column(
      children: [
        Expanded(
          child: RawImage(
            image: widget.covers.images[j],
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
            filterQuality: FilterQuality.none,
          ),
        ),
        const SizedBox(height: 16),
        label('${i + 1}. ${books[j].$1}', 40),
        const SizedBox(height: 8),
        label(books[j].$2, 36, const Color(0xff606060)),
        const SizedBox(height: 12),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xffffffff),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 64),
          child: Column(
            children: [
              SizedBox(
                height: 228,
                child: Row(
                  children: [
                    label('Bookshelf'),
                    const Spacer(),
                    button(
                      'Close',
                      () => const MethodChannel(
                        'kindle',
                      ).invokeMethod<void>('close'),
                    ),
                  ],
                ),
              ),
              const SizedBox(
                height: 4,
                width: double.infinity,
                child: ColoredBox(color: black),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(40),
          child: Column(
            children: [
              SizedBox(
                height: 1216,
                child: CustomScrollView(
                  scrollBehavior: const ScrollBehavior().copyWith(
                    scrollbars: false,
                  ),
                  controller: scroll,
                  physics: const NeverScrollableScrollPhysics(),
                  scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                  slivers: [
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 413,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 80,
                              child: label('Continue reading'),
                            ),
                            for (final b in books.take(2))
                              SizedBox(height: 106, child: label(b.$1, 40)),
                            const SizedBox(height: 24),
                            label('Library · 1,000 books'),
                          ],
                        ),
                      ),
                    ),
                    SliverGrid.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisExtent: 389,
                            mainAxisSpacing: 24,
                            crossAxisSpacing: 24,
                          ),
                      itemCount: 1000,
                      itemBuilder: book,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  button('Previous', () => scroll.jumpTo(scroll.offset - 1239)),
                  button(
                    'Jump',
                    () => scroll.jumpTo(
                      scroll.offset == 0
                          ? 55 * 1239
                          : scroll.offset == scroll.position.maxScrollExtent
                          ? 0
                          : scroll.position.maxScrollExtent,
                    ),
                  ),
                  button('Next', () => scroll.jumpTo(scroll.offset + 1239)),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
