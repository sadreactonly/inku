import 'package:ink_ui/ink.dart';

void main() => runApp(const MaterialApp(home: Catalog()));

class Catalog extends StatefulWidget {
  const Catalog({super.key});
  @override
  State<Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<Catalog> {
  static const books = [
    ('Island journal', 'E. Miles', true),
    ('North Light', 'M. Vale', false),
    ('Low Tide', 'J. Birch', true),
  ];
  String query = '';
  bool savedOnly = false;
  bool byAuthor = false;
  @override
  Widget build(BuildContext context) {
    final matches = books
        .where(
          (b) =>
              (!savedOnly || b.$3) &&
              '${b.$1} ${b.$2}'.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    matches.sort(
      (a, b) => byAuthor ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1),
    );
    return Scaffold(
      title: 'Book catalog',
      body: Padding(
        padding: EdgeInsets.all(40),
        child: Column(
          spacing: 24,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchBar(
              hintText: 'Search title or author',
              onChanged: (value) => setState(() => query = value),
            ),
            MenuBar(
              children: [
                SubmenuButton(
                  menuChildren: [
                    CheckboxMenuButton(
                      value: savedOnly,
                      onChanged: (v) => setState(() => savedOnly = v),
                      child: const Text('Bookmarks only'),
                    ),
                    for (final author in [false, true])
                      RadioMenuButton<bool>(
                        value: author,
                        groupValue: byAuthor,
                        onChanged: (v) => setState(() => byAuthor = v),
                        child: Text(author ? 'By author' : 'By title'),
                      ),
                  ],
                  child: const Text('Filter and sort'),
                ),
                if (savedOnly)
                  InputChip(
                    label: const Text('Bookmarks'),
                    onDeleted: () => setState(() => savedOnly = false),
                  ),
              ],
            ),
            if (matches.isEmpty) const Text('No matching books'),
            for (final book in matches)
              ListTile(
                title: Text(book.$1),
                subtitle: Text(book.$2, fontSize: 36),
                trailing: Icon(book.$3 ? Icons.bookmark : Icons.bookmarkBorder),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => ListBody(
                    children: [
                      Text(book.$1, fontSize: 64),
                      Text(book.$2),
                      const SizedBox(height: 32),
                      Text(
                        book.$3 ? 'Bookmarked' : 'No bookmark',
                        fontSize: 36,
                      ),
                    ],
                  ),
                ),
              ),
            const Spacer(),
            const AboutListTile(
              applicationName: 'Book catalog',
              applicationVersion: '1.0',
            ),
          ],
        ),
      ),
    );
  }
}
