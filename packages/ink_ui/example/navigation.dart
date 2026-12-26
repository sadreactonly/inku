import 'package:ink_ui/ink.dart';

void main() => runApp(
  const Navigator(home: DefaultTabController(length: 2, child: Notebook())),
);

class Notebook extends StatefulWidget {
  const Notebook({super.key});
  @override
  State<Notebook> createState() => _NotebookState();
}

class _NotebookState extends State<Notebook> {
  final pages = PageController();
  bool large = false;
  static const entries = [
    (
      'At the harbour',
      'The tide lifted the boats before dawn. Beyond the breakwater, a single light traced the edge of the channel.',
    ),
    (
      'The crossing',
      'We passed the last buoy at sunrise. The hills softened into the mist and the deck grew warm.',
    ),
    (
      'Landfall',
      'At noon the island came into view. From the ridge above the bay, the paths looked like lines on a palm.',
    ),
  ];
  @override
  void dispose() => pages.dispose();
  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Island journal'),
        leading: DrawerButton(
          drawer: Builder(
            builder: (drawer) => NavigationDrawer(
              selectedIndex: tabs.index,
              onDestinationSelected: (index) {
                Navigator.of(drawer).pop();
                tabs.index = index;
              },
              children: const [
                DrawerHeader(child: Text('Island journal')),
                NavigationDrawerDestination(
                  icon: Icon(Icons.menu),
                  label: Text('Read'),
                ),
                NavigationDrawerDestination(
                  icon: Icon(Icons.bookmark),
                  label: Text('Contents'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          PopupMenuButton<bool>(
            icon: const Icon(Icons.add),
            onSelected: (value) => setState(() => large = value),
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: false,
                checked: !large,
                child: const Text('Regular text'),
              ),
              const PopupMenuDivider(),
              CheckedPopupMenuItem(
                value: true,
                checked: large,
                child: const Text('Large text'),
              ),
            ],
          ),
          const CloseButton(),
        ],
      ),
      body: Padding(
        padding: EdgeInsets.all(48),
        child: Column(
          spacing: 40,
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Read'),
                Tab(text: 'Contents'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  Column(
                    spacing: 32,
                    children: [
                      Expanded(
                        child: PageView.builder(
                          controller: pages,
                          itemCount: entries.length,
                          onPageChanged: (_) => setState(() {}),
                          itemBuilder: (_, i) => ListBody(
                            children: [
                              Text(
                                entries[i].$1,
                                fontSize: 72,
                                textAlign: TextAlign.left,
                              ),
                              const SizedBox(height: 40),
                              Paragraph(
                                entries[i].$2,
                                style: TextStyle(fontSize: large ? 68 : 48),
                                lineSpacing: 16,
                              ),
                            ],
                          ),
                        ),
                      ),
                      LinearProgressIndicator(
                        value: (pages.page + 1) / entries.length,
                        minHeight: 8,
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        mainAxisSize: MainAxisSize.max,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrowBack),
                            onPressed: pages.page == 0
                                ? null
                                : pages.previousPage,
                          ),
                          Text('${pages.page + 1} / ${entries.length}'),
                          IconButton(
                            icon: const Icon(Icons.arrowForward),
                            onPressed: pages.page == entries.length - 1
                                ? null
                                : pages.nextPage,
                          ),
                        ],
                      ),
                    ],
                  ),
                  ListBody(
                    children: [
                      for (final (index, entry) in entries.indexed)
                        ListTile(
                          title: Text(entry.$1),
                          trailing: const Icon(Icons.chevronRight),
                          onTap: () {
                            tabs.index = 0;
                            pages.jumpToPage(index);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
