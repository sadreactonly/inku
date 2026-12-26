import 'dart:typed_data';
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';
import 'lifecycle_test.dart' show Host, HostState;

class Stripes extends CustomPainter {
  const Stripes(this.gray);
  final int gray;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect((x: -5, y: 0, w: size.width + 10, h: 2), gray);
    canvas.drawLine(Offset(0, 2), Offset(size.width - 1, 2), 50);
    canvas.drawCircle(Offset(4, 6), 2, 80);
  }

  @override
  bool shouldRepaint(Stripes oldDelegate) => oldDelegate.gray != gray;
}

void main() {
  late InkTree tree;
  late HostState host;
  late Uint8List pixels;
  void draw(Widget widget, {int w = 800, int h = 600}) {
    tree = InkTree(
      Host((s) => host = s, widget),
      w,
      h,
      Uint8List(1024)..fillRange(0, 1024, 255),
    );
    addTearDown(tree.dispose);
    pixels = Uint8List(w * h);
    tree.draw(pixels);
  }

  Rect? update(Widget child) {
    host.setState(() => host.child = child);
    return tree.draw(pixels);
  }

  test('custom paint clips ink and honors repaint delegate', () {
    Widget paint(int gray) => ClipRect(
      child: CustomPaint(size: Size(10, 10), painter: Stripes(gray)),
    );
    draw(paint(42), w: 20, h: 20);
    expect(pixels[0], 42);
    expect(pixels[10], 255);
    expect(pixels[40], 50);
    expect(pixels[124], 80);
    expect(update(paint(42)), isNull);
    expect(update(paint(70)), (x: 0, y: 0, w: 10, h: 10));
    expect(pixels.first, 70);
  });
  test('rotations remap pixels and taps, fitting preserves letterbox', () {
    int hits = 0;
    final child = Row(
      children: [
        GestureDetector(
          onTap: () => hits++,
          child: const Container(width: 2, height: 2, background: 20),
        ),
        const Container(width: 2, height: 2, background: 80),
      ],
    );
    draw(RotatedBox(quarterTurns: 1, child: child), w: 8, h: 8);
    expect(pixels[0], 20);
    expect(pixels[24], 80);
    tree.tap(0, 3);
    tree.tap(0, 1);
    expect(hits, 1);
    update(FittedBox(child: child));
    expect(pixels.first, 255);
    expect(pixels[16], 20);
    expect(pixels[23], 80);
    tree.tap(1, 1);
    tree.tap(1, 3);
    expect(hits, 2);
  });
  test(
    'safe padding is consumed once, RTL mirrors rows and theme propagates',
    () {
      draw(
        MediaQuery(
          data: MediaQueryData(size: Size(100, 80), padding: EdgeInsets.all(4)),
          child: SafeArea(
            child: SafeArea(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Theme(
                  data: const ThemeData(
                    textStyle: TextStyle(fontSize: 8, color: 60),
                  ),
                  child: Localizations(
                    locale: 'fr',
                    strings: const {'a': 'A'},
                    child: Builder(
                      builder: (context) {
                        expect(MediaQuery.sizeOf(context), Size(100, 80));
                        expect(Localizations.localeOf(context), 'fr');
                        return Row(
                          children: [
                            Text(Localizations.of(context)['a']),
                            const SizedBox(width: 8),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        w: 100,
        h: 80,
      );
      expect(pixels[404], 255);
      expect(pixels[412], 60);
    },
  );
  test('baseline and inherited line spacing affect layout', () {
    draw(
      const DefaultTextHeightBehavior(
        lineSpacing: 4,
        child: Column(
          children: [
            Baseline(baseline: 10, child: Text('A', fontSize: 8)),
            Paragraph('A\nB', style: TextStyle(fontSize: 8)),
          ],
        ),
      ),
      w: 8,
      h: 40,
    );
    expect(pixels[0], 255);
    expect(pixels[32], 0);
    expect(pixels[22 * 8], 255);
    expect(pixels[24 * 8], 0);
  });
  test('data table dispatches sort and cell taps', () {
    bool? ascending;
    int hits = 0;
    draw(
      DataTable(
        columns: [
          DataColumn(
            label: const Text('Name'),
            onSort: (_, v) => ascending = v,
          ),
        ],
        sortColumnIndex: 0,
        rows: [
          DataRow(cells: [DataCell(const Text('Book'), onTap: () => hits++)]),
        ],
      ),
    );
    tree.tap(60, 30);
    tree.tap(60, 100);
    expect(ascending, false);
    expect(hits, 1);
  });
  test('scope restores scroll after removal and clips thumb', () {
    final bucket = PageStorageBucket();
    final data = <String, Object?>{};
    Widget view(ScrollController c) => RestorationScope(
      restorationId: 'book',
      data: data,
      child: PageStorage(
        bucket: bucket,
        child: Builder(
          builder: (ctx) {
            RestorationScope.of(ctx).write('position', 9);
            return Scrollbar(
              controller: c,
              child: SingleChildScrollView(
                controller: c,
                storageKey: 'chapter',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: const [
                    Container(height: 80, background: 20),
                    Container(height: 80, background: 50),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    final c = ScrollController();
    draw(view(c), w: 100, h: 60);
    expect(c.maxScrollExtent, 100);
    c.jumpTo(200);
    tree.draw(pixels);
    expect(pixels.first, 50);
    expect(pixels.last, 0);
    update(const SizedBox());
    final replacement = ScrollController();
    update(view(replacement));
    expect(replacement.offset, 100);
    expect(data['book/position'], 9);
  });
  test('pop guard blocks the current page only', () {
    final key = GlobalKey<NavigatorState>();
    final results = <bool>[];
    draw(Navigator(key: key, home: const SizedBox()));
    final nav = key.currentState!;
    nav.push(
      PopScope(
        canPop: false,
        onPopInvokedWithResult: (v, _) => results.add(v),
        child: const Text('Guard'),
      ),
    );
    tree.draw(pixels);
    nav.push(const Text('Next'));
    tree.draw(pixels);
    expect(nav.pop(), true);
    tree.draw(pixels);
    expect(nav.pop(), false);
    expect(results, [false]);
  });
  test('generic form fields validate, save and reset with text fields', () {
    final key = GlobalKey<FormState>();
    final field = GlobalKey<FormFieldState<int>>();
    int? saved;
    draw(
      Form(
        key: key,
        child: Column(
          children: [
            FormField<int>(
              key: field,
              initialValue: 1,
              validator: (i) => i == 1 ? 'Select' : null,
              onSaved: (v) => saved = v,
              builder: (state) => Text('${state.value}'),
            ),
            const TextFormField(initialValue: 'A'),
          ],
        ),
      ),
    );
    expect(key.currentState!.validate(), false);
    field.currentState!.didChange(2);
    expect(key.currentState!.validate(), true);
    key.currentState!.save();
    expect(saved, 2);
    key.currentState!.reset();
    expect(field.currentState!.value, 1);
  });
  test('focus switches and undo branches clear redo history', () {
    final a = FocusNode(), b = FocusNode();
    final c = TextEditingController();
    final key = GlobalKey<UndoHistoryState<String>>();
    draw(
      FocusScope(
        child: Column(
          children: [
            UndoHistory<String>(
              key: key,
              value: c,
              child: EditableText(controller: c, focusNode: a),
            ),
            Focus(focusNode: b, child: const Text('B')),
          ],
        ),
      ),
    );
    a.requestFocus();
    expect(a.hasFocus, true);
    tree.tap(400, 80);
    expect(a.hasFocus, false);
    expect(b.hasFocus, true);
    c.text = 'a';
    c.text = 'ab';
    key.currentState!.undo();
    expect(c.text, 'a');
    key.currentState!.redo();
    expect(c.text, 'ab');
    key.currentState!.undo();
    c.text = 'c';
    expect(key.currentState!.canRedo, false);
  });
  test('select word ranges and move the highlight between passages', () {
    final selected = <String>[];
    draw(
      SelectionArea(
        onSelectionChanged: selected.add,
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText('one two', style: TextStyle(fontSize: 16)),
            SelectableText('end', style: TextStyle(fontSize: 16)),
          ],
        ),
      ),
    );
    tree.tap(4, 4);
    tree.draw(pixels);
    tree.tap(60, 4);
    tree.draw(pixels);
    tree.tap(4, 20);
    expect(selected, ['one', 'one two', 'end']);
  });

  test(
    'autocomplete filters committed keyboard input and selects a result',
    () async {
      String? picked;
      draw(
        Navigator(
          home: Autocomplete<String>(
            optionsBuilder: (query) =>
                ['queen', 'king'].where((s) => s.startsWith(query)),
            onSelected: (option) => picked = option,
          ),
        ),
      );
      tree.tap(170, 40);
      tree.draw(pixels);
      tree.tap(60, 160);
      tree.draw(pixels);
      tree.tap(600, 520);
      await Future<void>.delayed(Duration.zero);
      tree.draw(pixels);
      tree.tap(160, 128);
      expect(picked, 'queen');
    },
  );
  test('license pages scroll through provided license text', () {
    draw(
      LicensePage(
        licenses: {
          'Font': List.generate(
            48,
            (i) => i.isEven ? 'a' : 'longer line',
          ).join('\n'),
        },
      ),
    );
    tree.tap(742, 550);
    expect(tree.draw(pixels), isNotNull);
    tree.tap(32, 550);
    expect(tree.draw(pixels), isNotNull);
  });
  test('focus releases on detachment', () {
    final node = FocusNode();
    draw(Focus(focusNode: node, child: const Text('A')));
    node.requestFocus();
    update(const SizedBox());
    expect(node.hasFocus, false);
  });
}
