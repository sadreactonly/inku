import 'bookshelf_data.dart';
import 'package:ink_ui/ink.dart';

void main() => runApp(
  ErrorWidget.boundary(
    onError: (error, trace) => print('$error\n$trace'),
    child: const Bookshelf(),
  ),
);

class Bookshelf extends StatefulWidget {
  const Bookshelf({super.key});
  @override
  State<Bookshelf> createState() => _BookshelfState();
}

class _BookshelfState extends State<Bookshelf> with ShelfData {
  static final books = ShelfData.books;
  final scroll = ScrollController();
  int pageHeight = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Bookshelf',
    body: Padding(
      padding: EdgeInsets.all(40),
      child: Column(
        spacing: 24,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (_, limits) {
                // Reserve one grid row for the two headings and recent titles.
                const gap = 24;
                final stride = (limits.maxHeight + gap) ~/ 3;
                pageHeight = 3 * stride;
                final row = stride - gap;
                final recentHeight = (stride - 200) ~/ 2;
                return CustomScrollView(
                  controller: scroll,
                  slivers: [
                    const SliverToBoxAdapter(
                      extent: 80,
                      child: Text(
                        'Continue reading',
                        textAlign: TextAlign.left,
                      ),
                    ),
                    SliverList.builder(
                      itemCount: 2,
                      itemExtent: recentHeight,
                      itemBuilder: (_, i) => Text(
                        books[i].$1,
                        fontSize: 40,
                        textAlign: TextAlign.left,
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.only(
                        top: gap,
                        bottom: stride - 160 - gap - 2 * recentHeight,
                      ),
                      sliver: const SliverToBoxAdapter(
                        extent: 80,
                        child: Text(
                          'Library · 1,000 books',
                          textAlign: TextAlign.left,
                        ),
                      ),
                    ),
                    SliverGrid.builder(
                      crossAxisCount: 3,
                      mainAxisExtent: row,
                      mainAxisSpacing: gap,
                      crossAxisSpacing: 24,
                      itemCount: 1000,
                      itemBuilder: (_, i) {
                        final (title, author) = books[i % books.length];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 16,
                          children: [
                            Expanded(
                              child: Image.grayscale(
                                cover(i % books.length),
                                sourceWidth: ShelfData.width,
                                sourceHeight: ShelfData.height,
                              ),
                            ),
                            SizedBox(
                              height: 96,
                              child: RichText(
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                lineSpacing: 8,
                                text: TextSpan(
                                  text: '${i + 1}. $title\n',
                                  style: const TextStyle(fontSize: 40),
                                  children: [
                                    TextSpan(
                                      text: author,
                                      style: const TextStyle(
                                        fontSize: 36,
                                        color: 96,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Button(
                onPressed: () => scroll.jumpTo(
                  ((scroll.offset - 1) ~/ pageHeight) * pageHeight,
                ),
                child: const Text('Previous'),
              ),
              if (const bool.fromEnvironment('SHELF_BENCH'))
                Button(
                  onPressed: () => scroll.jumpTo(
                    scroll.offset == 0
                        ? 55 * pageHeight
                        : scroll.offset == scroll.maxScrollExtent
                        ? 0
                        : scroll.maxScrollExtent,
                  ),
                  child: const Text('Jump'),
                ),
              Button(
                onPressed: () => scroll.jumpTo(scroll.offset + pageHeight),
                child: const Text('Next'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
