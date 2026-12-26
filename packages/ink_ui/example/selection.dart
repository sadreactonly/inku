import 'package:ink_ui/ink.dart';

void main() => runApp(const Navigator(home: ReadingPreferences()));

class ReadingPreferences extends StatefulWidget {
  const ReadingPreferences({super.key});
  @override
  State<ReadingPreferences> createState() => _ReadingPreferencesState();
}

class _ReadingPreferencesState extends State<ReadingPreferences> {
  double size = 48;
  String alignment = 'Left';
  Future<void> reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Reset reading settings?'),
        content: const Text('Restore size and alignment.'),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          Button(
            filled: true,
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true)
      setState(() {
        size = 48;
        alignment = 'Left';
      });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Reading settings',
    body: Padding(
      padding: EdgeInsets.all(64),
      child: Column(
        spacing: 40,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Text size: ${size.round()}'),
          Slider(
            min: 32,
            max: 72,
            divisions: 10,
            value: size,
            onChanged: (v) => setState(() => size = v),
          ),
          const Text('Alignment'),
          DropdownMenu<String>(
            initialSelection: alignment,
            dropdownMenuEntries: const [
              DropdownMenuEntry(value: 'Left', label: 'Left'),
              DropdownMenuEntry(value: 'Center', label: 'Center'),
              DropdownMenuEntry(value: 'Right', label: 'Right'),
            ],
            onSelected: (v) => setState(() => alignment = v!),
          ),
          const Divider(),
          SizedBox(
            height: 112,
            child: Align(
              alignment: alignment == 'Left'
                  ? Alignment.centerLeft
                  : alignment == 'Right'
                  ? Alignment.centerRight
                  : Alignment.center,
              child: Text('Once upon a time', fontSize: size.round()),
            ),
          ),
          Button(onPressed: reset, child: const Text('Reset')),
        ],
      ),
    ),
  );
}
