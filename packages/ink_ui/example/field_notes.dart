import 'package:ink_ui/ink.dart';

void main() => runApp(const Navigator(home: FieldNotes()));

class FieldNotes extends StatefulWidget {
  const FieldNotes({super.key});
  @override
  State<FieldNotes> createState() => _FieldNotesState();
}

class _FieldNotesState extends State<FieldNotes> {
  static const entries = [
    (
      'The salt path',
      'At low tide the island has a back door. A narrow path of white stones appears between the reeds and leads straight to the old lighthouse.',
    ),
    (
      'Night crossing',
      'Halfway across the bay, the ferryman cut the engine. In the silence we heard a whale breathe, somewhere between our boat and the moon.',
    ),
    (
      'First light',
      'The first sound of morning was a spoon against a cup. Down on the quay, the crew had laid out breakfast on an overturned boat.',
    ),
  ];
  int page = 0;
  int size = 48;
  final saved = <int>{};

  Future<void> bookmark() async {
    final index = page;
    final remove = saved.contains(index);
    final action = remove ? 'Remove' : 'Save';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(remove ? 'Remove bookmark?' : 'Save bookmark?'),
        content: Text(entries[index].$1),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          Button(
            filled: true,
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (mounted && ok == true) {
      setState(() {
        if (remove) {
          saved.remove(index);
        } else {
          saved.add(index);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Field notes'),
      leading: DrawerButton(
        drawer: Builder(
          builder: (drawer) => NavigationDrawer(
            selectedIndex: page,
            onDestinationSelected: (i) {
              Navigator.of(drawer).pop();
              setState(() => page = i);
            },
            children: [
              const DrawerHeader(child: Text('Contents')),
              for (final (i, entry) in entries.indexed)
                NavigationDrawerDestination(
                  icon: saved.contains(i)
                      ? const Icon(Icons.bookmark)
                      : Text('0${i + 1}'),
                  label: Text(entry.$1),
                ),
            ],
          ),
        ),
      ),
      actions: [
        PopupMenuButton<int>(
          icon: const Icon(Icons.bookmark),
          onSelected: (i) => setState(() => page = i),
          itemBuilder: (_) => [
            if (saved.isEmpty)
              const PopupMenuItem(
                enabled: false,
                value: -1,
                child: Text('No bookmarks yet'),
              ),
            for (final i in saved)
              PopupMenuItem(value: i, child: Text(entries[i].$1)),
          ],
        ),
        const CloseButton(),
      ],
    ),
    body: Padding(
      padding: EdgeInsets.all(72),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 42,
        children: [
          const SizedBox(height: 24),
          Text('COASTAL JOURNAL     /     0${page + 1} OF 03', fontSize: 32),
          Text(entries[page].$1, fontSize: 84),
          const Divider(),
          Expanded(
            child: Paragraph(
              entries[page].$2,
              style: TextStyle(fontSize: size),
              lineSpacing: 18,
            ),
          ),
          const Divider(),
          const Text('Text size', fontSize: 36),
          DropdownMenu<int>(
            initialSelection: size,
            dropdownMenuEntries: const [
              DropdownMenuEntry(value: 40, label: 'Small'),
              DropdownMenuEntry(value: 48, label: 'Regular'),
              DropdownMenuEntry(value: 60, label: 'Large'),
            ],
            onSelected: (v) {
              if (v != null) setState(() => size = v);
            },
          ),
          Row(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Button(
                onPressed: bookmark,
                child: Text(
                  saved.contains(page) ? 'Remove bookmark' : 'Add bookmark',
                ),
              ),
              Button(
                filled: true,
                onPressed: () =>
                    setState(() => page = (page + 1) % entries.length),
                child: Text(
                  page == entries.length - 1 ? 'Start over' : 'Next note',
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
