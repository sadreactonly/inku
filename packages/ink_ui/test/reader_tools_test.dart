import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

void main() {
  late InkTree tree;
  final pixels = Uint8List(800 * 600);
  void draw(Widget child) {
    tree = InkTree(child, 800, 600, Uint8List(1024)..fillRange(0, 1024, 255));
    addTearDown(tree.dispose);
    tree.draw(pixels);
  }

  test(
    'restoration loads and snapshots updates, rolling back failed saves',
    () {
      late RestorationScope store;
      bool fail = false;
      Map<String, Object?>? saved;
      draw(
        RootRestorationScope(
          restorationId: 'reader',
          load: (_) => {'reader/page': 2},
          save: (_, data) {
            if (fail) throw StateError('full');
            saved = data;
          },
          child: Builder(
            builder: (ctx) {
              store = RestorationScope.of(ctx);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(store.read<int>('page'), 2);
      store.write('page', 3);
      fail = true;
      expect(() => store.write('page', 4), throwsStateError);
      expect(store.read<int>('page'), 3);
      expect(saved!['reader/page'], 3);
    },
  );
  test(
    'primary controller bubbles clamped changes to first accepting ancestor',
    () {
      final scroll = ScrollController();
      final events = <int>[];
      draw(
        PrimaryScrollController(
          controller: scroll,
          child: NotificationListener<Notification>(
            onNotification: (_) => throw StateError('unexpected'),
            child: NotificationListener<ScrollNotification>(
              onNotification: (e) {
                events.add(e.offset);
                return true;
              },
              child: Builder(
                builder: (ctx) => ListView.builder(
                  controller: PrimaryScrollController.of(ctx),
                  itemExtent: 100,
                  itemCount: 8,
                  itemBuilder: (_, i) => Text('$i'),
                ),
              ),
            ),
          ),
        ),
      );
      scroll.jumpTo(999);
      scroll.jumpTo(999);
      expect(events, [200]);
    },
  );
  test('asset bundle resolves UTF-8 and page notifications', () async {
    final pages = PageController();
    late AssetBundle bundle;
    int? page;
    draw(
      DefaultAssetBundle(
        bundle: AssetBundle((_) async => Uint8List.fromList([195, 169])),
        child: NotificationListener<PageChangedNotification>(
          onNotification: (n) {
            page = n.page;
            return true;
          },
          child: Builder(
            builder: (c) {
              bundle = DefaultAssetBundle.of(c);
              return PageView(
                controller: pages,
                children: const [Text('A'), Text('B')],
              );
            },
          ),
        ),
      ),
    );
    expect(await bundle.loadString('text'), 'é');
    pages.nextPage();
    expect(page, 1);
  });
  test(
    'selection spans passages, excludes disabled text and reports bounds',
    () {
      SelectionDetails? result;
      draw(
        SelectionListener(
          onSelectionChanged: (d) => result = d,
          child: const SelectionContainer(
            child: DefaultSelectionStyle(
              selectionColor: 77,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText('one two'),
                  SelectionContainer.disabled(child: SelectableText('skip')),
                  SelectableText('three four'),
                ],
              ),
            ),
          ),
        ),
      );
      tree.tap(175, 20);
      tree.draw(pixels);
      tree.tap(20, 70);
      expect(result!.text, 'two');
      tree.tap(20, 110);
      tree.draw(pixels);
      expect(result!.text, 'two\nthree');
      expect(result!.start, 4);
      expect(result!.end, 13);
      expect(result!.bounds, (x: 0, y: 0, w: 300, h: 144));
    },
  );
  test('overlay insertion and removal only invalidate the floating entry', () {
    final key = GlobalKey<OverlayState>();
    draw(Overlay(key: key, child: const SizedBox()));
    final entry = OverlayEntry(
      builder: (_) => const Positioned(
        left: 40,
        top: 30,
        width: 70,
        height: 80,
        child: DecoratedBox(
          decoration: BoxDecoration(color: 80),
          child: SizedBox(),
        ),
      ),
    );
    key.currentState!.insert(entry);
    expect(tree.draw(pixels), (x: 40, y: 30, w: 70, h: 80));
    expect(pixels[30 * 800 + 40], 80);
    entry.remove();
    expect(tree.draw(pixels), (x: 40, y: 30, w: 70, h: 80));
    expect(pixels[30 * 800 + 40], 255);
  });
  test(
    'text field helpers share inside taps and outside taps still reach actions',
    () {
      int outside = 0, hits = 0;
      draw(
        TapRegionSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TextField(enabled: false),
              TextFieldTapRegion(
                onTapOutside: () => outside++,
                child: const SizedBox(width: 100, height: 80),
              ),
              GestureDetector(
                onTap: () => hits++,
                child: const SizedBox(width: 100, height: 80),
              ),
            ],
          ),
        ),
      );
      tree.tap(10, 10);
      tree.tap(10, 100);
      expect(outside, 0);
      tree.tap(10, 180);
      expect(outside, 1);
      expect(hits, 1);
    },
  );
  test('radio group drives both tiles and individual radios', () {
    final values = <int>[];
    draw(
      RadioGroup<int>(
        groupValue: 0,
        onChanged: values.add,
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Radio<int>(value: 1),
            RadioListTile<int>(value: 2, title: Text('B')),
          ],
        ),
      ),
    );
    tree.tap(20, 40);
    tree.tap(400, 140);
    expect(values, [1, 2]);
  });
  test(
    'form dropdown participates in validation, selection and reset',
    () async {
      final key = GlobalKey<FormState>();
      int? saved;
      draw(
        Navigator(
          home: Form(
            key: key,
            child: DropdownMenuFormField<int>(
              labelText: 'Sort',
              dropdownMenuEntries: const [
                DropdownMenuEntry(value: 1, label: 'Name'),
              ],
              validator: (v) => v == null ? 'Required' : null,
              onSaved: (v) => saved = v,
            ),
          ),
        ),
      );
      expect(key.currentState!.validate(), false);
      tree.draw(pixels);
      tree.tap(120, 90);
      tree.draw(pixels);
      tree.tap(400, 300);
      await Future<void>.delayed(Duration.zero);
      tree.draw(pixels);
      expect(key.currentState!.validate(), true);
      key.currentState!.save();
      expect(saved, 1);
      key.currentState!.reset();
      tree.draw(pixels);
      expect(key.currentState!.validate(), false);
    },
  );
  test(
    'directional positioning and overflowing actions map to correct targets',
    () {
      int hits = 0;
      draw(
        Directionality(
          textDirection: TextDirection.rtl,
          child: Stack(
            children: [
              PositionedDirectional(
                start: 10,
                top: 10,
                width: 100,
                child: OverflowBar(
                  children: [
                    const SizedBox(width: 70, height: 50),
                    GestureDetector(
                      onTap: () => hits++,
                      child: const SizedBox(width: 70, height: 50),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      tree.tap(760, 80);
      expect(hits, 1);
    },
  );
  test('table builds visible rows only and reports next page start', () {
    final built = <int>[];
    int? first;
    draw(
      PaginatedDataTable(
        columns: const [DataColumn(label: Text('A'))],
        rowCount: 3,
        rowsPerPage: 2,
        onPageChanged: (i) => first = i,
        rowBuilder: (i) {
          built.add(i);
          return DataRow(cells: [DataCell(Text('$i'))]);
        },
      ),
    );
    expect(built, [0, 1]);
    tree.tap(750, 260);
    tree.draw(pixels);
    expect(first, 2);
    expect(built, [0, 1, 2]);
  });
}
