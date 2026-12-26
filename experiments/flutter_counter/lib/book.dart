import 'dart:convert';
import 'dart:io';

class Page {
  Page(List<dynamic> data)
    : chapter = data[0] as int,
      word = data[1] as int,
      lines = (data[2] as List).cast<String>();
  final int chapter, word;
  final List<String> lines;
}

class Book {
  Book() {
    final data = jsonDecode(File('book.json').readAsStringSync()) as List;
    ratio = data[0] as double;
    editions = [
      for (final pages in data[1]) [for (final page in pages) Page(page)],
    ];
  }

  late final double ratio;
  late final List<List<Page>> editions;
  int index = 0;
  bool large = false, dark = false;
  Page? bookmark;
  List<Page> get pages => editions[large ? 1 : 0];
  Page get page => pages[index];
  int get size => large ? 50 : 42;
  int get lineHeight => large ? 72 : 60;
  String get title =>
      'Alice   /   Ch. ${page.chapter}     ${index + 1} of ${pages.length}';
  int locate(Page target) => pages.lastIndexWhere(
    (p) => p.chapter == target.chapter && p.word <= target.word,
  );
  bool get marked => bookmark != null && locate(bookmark!) == index;
  List<String> get labels => [
    'Back',
    marked ? 'Unmark' : 'Mark',
    'Next',
    'Chapter',
    large ? 'A -' : 'A +',
    dark ? 'Light' : 'Dark',
  ];

  void act(int key) {
    switch (key) {
      case 0:
        if (index > 0) index--;
      case 1:
        bookmark = marked ? null : page;
      case 2:
        if (index + 1 < pages.length) index++;
      case 3:
        final next = pages.indexWhere((p) => p.chapter > page.chapter);
        index = next < 0 ? 0 : next;
      case 4:
        final current = page;
        large = !large;
        index = locate(current);
      case 5:
        dark = !dark;
      default:
        throw RangeError.index(key, labels);
    }
  }
}
