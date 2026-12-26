import 'package:ink_ui/ink.dart';

void main() =>
    runApp(const Navigator(home: ScaffoldMessenger(child: ReadingDesk())));

class ReadingDesk extends StatefulWidget {
  const ReadingDesk({super.key});
  @override
  State<ReadingDesk> createState() => _ReadingDeskState();
}

class _ReadingDeskState extends State<ReadingDesk> {
  int page = 0;
  String sort = 'Recent';
  String view = 'List';
  bool unread = false;
  bool saved = false;

  Future<void> chooseSort() async {
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Sort books by'),
        children: [
          for (final option in ['Recent', 'Title', 'Author'])
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialog).pop(option),
              child: Text(option),
            ),
        ],
      ),
    );
    if (mounted && result != null) setState(() => sort = result);
  }

  void bookmark() {
    setState(() => saved = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Bookmark added'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (mounted) setState(() => saved = false);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(page == 0 ? 'Reading desk' : 'Bookmarks'),
      actions: const [CloseButton()],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: page,
      onDestinationSelected: (index) => setState(() => page = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.menu), label: 'Library'),
        NavigationDestination(
          icon: Icon(Icons.bookmarkBorder),
          selectedIcon: Icon(Icons.bookmark),
          label: 'Bookmarks',
        ),
      ],
    ),
    body: Padding(
      padding: EdgeInsets.all(48),
      child: Flex(
        direction: Axis.vertical,
        spacing: 32,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (page == 0) ...[
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'List', label: Text('List')),
                ButtonSegment(value: 'Grid', label: Text('Grid')),
              ],
              selected: {view},
              onSelectionChanged: (next) => setState(() => view = next.single),
            ),
            ToggleButtons(
              isSelected: [!unread, unread],
              onPressed: (i) => setState(() => unread = i == 1),
              children: const [Text('All books'), Text('Unread')],
            ),
            OutlinedButton(onPressed: chooseSort, child: Text('Sort by $sort')),
            const Divider(),
          ],
          if (page == 1 && !saved)
            const Text('No bookmarks yet')
          else if (page == 0 && unread)
            const Text('No unread books')
          else if (view == 'Grid' && page == 0)
            Card(
              child: Column(
                spacing: 20,
                children: [
                  const Icon(Icons.bookmarkBorder, size: 92),
                  const Text('North Light'),
                  const Text('M. Vale', fontSize: 36),
                ],
              ),
            )
          else
            const ListTile(
              title: Text('North Light'),
              subtitle: Text('M. Vale', fontSize: 36),
            ),
          if (page == 0 && !unread)
            FilledButton(
              onPressed: saved ? null : bookmark,
              child: Text(saved ? 'Bookmarked' : 'Add bookmark'),
            ),
        ],
      ),
    ),
  );
}
