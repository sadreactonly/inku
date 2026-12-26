import 'package:ink_ui/ink.dart';

void main() => runApp(const MaterialApp(home: Passages()));

class Passages extends StatefulWidget {
  const Passages({super.key});
  @override
  State<Passages> createState() => _PassagesState();
}

class _PassagesState extends State<Passages> {
  final notes = <String>[];
  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Reading journal',
    body: Overlay(
      child: SafeArea(
        minimum: EdgeInsets.all(48),
        child: Column(
          spacing: 32,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 176,
              child: GridTile(
                header: const GridTileBar(
                  title: Text('North Light', fontSize: 60),
                  trailing: Icon(Icons.bookmarkBorder),
                ),
                child: CustomPaint(painter: const Horizon()),
              ),
            ),
            const Text(
              'Tap the first and last words',
              fontSize: 36,
              textAlign: TextAlign.left,
            ),
            TextSelectionTheme(
              selectionColor: 176,
              child: SelectableRegion(
                toolbarBuilder: (_, details, clear) => [
                  TextSelectionToolbarTextButton(
                    onPressed: notes.contains(details.text)
                        ? null
                        : () {
                            setState(() => notes.add(details.text));
                            clear();
                          },
                    child: const Text('Save passage'),
                  ),
                  TextSelectionToolbarTextButton(
                    onPressed: clear,
                    child: const Text('Cancel'),
                  ),
                ],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    SelectableText(
                      'A narrow path led from the lighthouse to the sea.',
                    ),
                    SelectableText(
                      'The tide had left a line of shells on the sand.',
                    ),
                  ],
                ),
              ),
            ),
            Row(
              spacing: 24,
              children: [
                SearchAnchor(
                  hintText: 'Find passage',
                  maxSuggestions: 3,
                  showRecent: false,
                  suggestionsBuilder: (query) => notes.where(
                    (note) => note.toLowerCase().contains(query.toLowerCase()),
                  ),
                  onSelected: (note) => showDialog<void>(
                    context: context,
                    builder: (c) => SimpleDialog(
                      children: [
                        Paragraph(note),
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                ),
                MenuAnchor(
                  builder: (_, menu) => OutlinedButton(
                    onPressed: menu.toggle,
                    child: const Text('Actions'),
                  ),
                  menuChildren: [
                    MenuItemButton(
                      onPressed: notes.isEmpty
                          ? null
                          : () => setState(() => notes.removeLast()),
                      child: const Text('Undo save'),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(),
            Row(
              spacing: 24,
              children: [
                const RotatedBox(
                  quarterTurns: 3,
                  child: Text('LOG', fontSize: 32),
                ),
                Badge(
                  label: Text('${notes.length}'),
                  child: const Text('Saved passages'),
                ),
              ],
            ),
            Expanded(child: ListOfPassages(notes: notes)),
          ],
        ),
      ),
    ),
  );
}

class ListOfPassages extends StatefulWidget {
  const ListOfPassages({required this.notes, super.key});
  final List<String> notes;
  @override
  State<ListOfPassages> createState() => _PassageListState();
}

class _PassageListState extends State<ListOfPassages> {
  final scroll = ScrollController();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, limits) => Column(
      children: [
        Expanded(
          child: Scrollbar(
            controller: scroll,
            child: SingleChildScrollView(
              controller: scroll,
              child: Table(
                columnWeights: const [1, 6],
                children: [
                  for (final (i, note) in widget.notes.indexed)
                    TableRow(
                      children: [
                        TableCell(child: Text('${i + 1}')),
                        TableCell(
                          child: Paragraph(
                            note,
                            style: const TextStyle(fontSize: 36),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          mainAxisSize: MainAxisSize.max,
          children: [
            IconButton(
              icon: const Icon(Icons.arrowBack),
              onPressed: () =>
                  scroll.jumpTo(scroll.offset - limits.maxHeight + 96),
            ),
            IconButton(
              icon: const Icon(Icons.arrowForward),
              onPressed: () =>
                  scroll.jumpTo(scroll.offset + limits.maxHeight - 96),
            ),
          ],
        ),
      ],
    ),
  );
}

class Horizon extends CustomPainter {
  const Horizon();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect((x: 0, y: 0, w: size.width, h: size.height), 220);
    canvas.drawCircle(Offset(size.width - 130, 144), 24, 255);
    canvas.drawLine(Offset(0, 160), Offset(size.width - 1, 160), 48);
    canvas.drawRect((x: 0, y: 161, w: size.width, h: 15), 120);
  }

  @override
  bool shouldRepaint(Horizon oldDelegate) => false;
}
