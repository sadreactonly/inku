import 'package:ink_ui/ink.dart';

void main() => runApp(const Navigator(home: Library()));

class Library extends StatelessWidget {
  const Library({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Library',
    body: PagedList(
      itemCount: 19,
      itemsPerPage: 7,
      itemBuilder: (context, index) {
        if (index == 1) {
          return ListTile(
            title: const Text('Reading goals'),
            subtitle: const Text('Choose a daily target', fontSize: 32),
            trailing: const Text('>'),
            onTap: () => Navigator.of(context).push(const ReadingGoals()),
          );
        }
        final chapter = index == 0 ? 1 : index;
        return Column(
          children: [
            ListTile(
              title: Text('Chapter $chapter'),
              subtitle: const Text('Open reading session', fontSize: 32),
              trailing: const Text('>'),
              onTap: () => Navigator.of(context).push(Session(chapter)),
            ),
            const Divider(),
          ],
        );
      },
    ),
  );
}

class Session extends StatefulWidget {
  const Session(this.chapter, {super.key});
  final int chapter;
  @override
  State<Session> createState() => _SessionState();
}

class _SessionState extends State<Session> {
  final progress = AnimationController(
    duration: const Duration(seconds: 2),
    frameInterval: const Duration(milliseconds: 250),
  );
  late final Stream<int> elapsed;

  @override
  void initState() {
    elapsed = Stream.periodic(const Duration(seconds: 1), (i) => i + 1);
  }

  @override
  void dispose() => progress.dispose();

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Chapter ${widget.chapter}',
    body: Center(
      child: Column(
        spacing: 44,
        children: [
          const SizedBox(
            width: 800,
            child: Paragraph(
              'Tap Complete to mark this chapter as read. Use Undo to reverse the progress bar.',
              style: TextStyle(fontSize: 36),
              lineSpacing: 8,
            ),
          ),
          StreamBuilder<int>(
            stream: elapsed,
            initialData: 0,
            builder: (_, snapshot) => Text('Reading time: ${snapshot.data} s'),
          ),
          AnimatedBuilder(
            animation: progress,
            builder: (_, child) => SizedBox(
              width: 800,
              height: 36,
              child: LinearProgressIndicator(value: progress.value),
            ),
          ),
          Row(
            spacing: 24,
            children: [
              Expanded(
                child: Button(
                  onPressed: progress.forward,
                  child: const Text('Complete'),
                ),
              ),
              Expanded(
                child: Button(
                  onPressed: progress.reverse,
                  child: const Text('Undo'),
                ),
              ),
              Expanded(
                child: Button(
                  onPressed: () =>
                      Navigator.of(context).push(const ReadingSettings()),
                  child: const Text('Settings'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class ReadingSettings extends StatefulWidget {
  const ReadingSettings({super.key});

  @override
  State<ReadingSettings> createState() => _ReadingSettingsState();
}

class _ReadingSettingsState extends State<ReadingSettings> {
  bool dark = false;
  bool showPreview = true;
  int fontSize = 40;

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Reading settings',
    dark: dark,
    body: Padding(
      padding: EdgeInsets.all(48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          SwitchListTile(
            title: const Text('Dark mode'),
            value: dark,
            onChanged: (value) => setState(() => dark = value),
          ),
          CheckboxListTile(
            title: const Text('Show preview'),
            value: showPreview,
            onChanged: (value) => setState(() => showPreview = value),
          ),
          const Divider(),
          for (final size in [32, 40, 56])
            RadioListTile<int>(
              title: Text('Text size $size', fontSize: size),
              value: size,
              groupValue: fontSize,
              onChanged: (value) => setState(() => fontSize = value),
            ),
          Visibility(
            visible: showPreview,
            child: Card(
              child: Paragraph(
                'The path wound through the trees. At the top of the hill, the whole valley came into view.',
                style: TextStyle(fontSize: fontSize),
                lineSpacing: 10,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class ReadingGoals extends StatefulWidget {
  const ReadingGoals({super.key});
  @override
  State<ReadingGoals> createState() => _ReadingGoalsState();
}

class _ReadingGoalsState extends State<ReadingGoals> {
  final pages = ValueNotifier<int>(0);
  int goal = 20;
  bool paused = false;

  @override
  void dispose() => pages.dispose();

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Reading goals',
    body: Padding(
      padding: EdgeInsets.all(48),
      child: Column(
        spacing: 40,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Daily target', textAlign: TextAlign.left),
          Wrap(
            spacing: 20,
            runSpacing: 20,
            children: [
              for (final target in [10, 20, 30])
                ChoiceChip(
                  label: Text('$target'),
                  selected: target == goal,
                  onSelected: (_) => setState(() => goal = target),
                ),
            ],
          ),
          ValueListenableBuilder<int>(
            valueListenable: pages,
            builder: (_, count, child) => Column(
              spacing: 20,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('$count of $goal pages'),
                SizedBox(
                  height: 44,
                  child: Stack(
                    children: [
                      const Positioned.fill(child: Container(borderWidth: 3)),
                      Positioned.fill(
                        left: 8,
                        top: 8,
                        right: 8,
                        bottom: 8,
                        child: FractionallySizedBox(
                          widthFactor: (count / goal).clamp(0, 1),
                          alignment: Alignment.centerLeft,
                          child: const ColoredBox(color: 0, child: SizedBox()),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 20,
            runSpacing: 20,
            children: [
              AbsorbPointer(
                absorbing: paused,
                child: ActionChip(
                  label: const Text('Add page', fontSize: 40),
                  onPressed: () => pages.value++,
                ),
              ),
              ActionChip(
                label: const Text('Reset', fontSize: 40),
                onPressed: () => pages.value = 0,
              ),
              FilterChip(
                label: const Text('Paused', fontSize: 40),
                selected: paused,
                onSelected: (value) => setState(() => paused = value),
              ),
            ],
          ),
          const Divider(),
          const ExpansionTile(
            title: Text('How it works'),
            maintainState: true,
            children: [
              Paragraph(
                'Choose a target and tap Add page as you read. Paused blocks new pages. This demo resets when you leave.',
                style: TextStyle(fontSize: 36),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
