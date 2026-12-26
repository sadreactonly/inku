import 'package:ink_ui/ink.dart';

void main() => runApp(const ReadingApp());

class ReadingApp extends StatefulWidget {
  const ReadingApp({super.key});

  @override
  State<ReadingApp> createState() => _ReadingAppState();
}

class _ReadingAppState extends State<ReadingApp> {
  static const steps = [
    'Pick a book',
    'Read 20 pages',
    'Save a quote',
    'Plan the next session',
  ];
  final completed = <String>{};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      title: 'Ink Reading',
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: 64, vertical: 56),
        child: Column(
          spacing: 30,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(
              height: 80,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Reading checklist', fontSize: 64),
              ),
            ),
            SizedBox(
              height: 64,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('${completed.length} of ${steps.length} complete'),
              ),
            ),
            for (final step in steps)
              Checkbox(
                key: ValueKey(step),
                label: step,
                value: completed.contains(step),
                onChanged: (checked) => setState(() {
                  if (checked) {
                    completed.add(step);
                  } else {
                    completed.remove(step);
                  }
                }),
              ),
            SizedBox(
              height: 144,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Button(
                  onPressed: () => setState(completed.clear),
                  child: const Text('Reset'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
