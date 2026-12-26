import 'package:ink_ui/ink.dart';

void main() => runApp(const CounterApp());

class CounterApp extends StatefulWidget {
  const CounterApp({super.key});

  @override
  State<CounterApp> createState() => _CounterAppState();
}

class _CounterAppState extends State<CounterApp> {
  int count = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      title: 'Ink Widgets',
      body: Center(
        child: Column(
          spacing: 72,
          children: [
            const Text('Counter', fontSize: 56),
            Text('$count', fontSize: 192),
            Row(
              spacing: 48,
              children: [
                Button(
                  onPressed: () => setState(() => count--),
                  child: const Text('-', fontSize: 96),
                ),
                Button(
                  filled: true,
                  onPressed: () => setState(() => count++),
                  child: const Text('+', fontSize: 96),
                ),
              ],
            ),
            Button(
              onPressed: () => setState(() => count = 0),
              child: const Text('Reset'),
            ),
          ],
        ),
      ),
    );
  }
}
