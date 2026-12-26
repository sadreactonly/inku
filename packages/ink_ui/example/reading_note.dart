import 'package:ink_ui/ink.dart';

void main() => runApp(const Navigator(home: ReadingNote()));

class ReadingNote extends StatefulWidget {
  const ReadingNote({super.key});

  @override
  State<ReadingNote> createState() => _ReadingNoteState();
}

class _ReadingNoteState extends State<ReadingNote> {
  final form = GlobalKey<FormState>();
  String saved = '';

  void save() {
    final state = form.currentState!;
    if (state.validate()) state.save();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    title: 'Reading note',
    body: Padding(
      padding: EdgeInsets.all(48),
      child: Form(
        key: form,
        child: Column(
          spacing: 32,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              hintText: 'Enter a note',
              maxLength: 120,
              validator: (text) =>
                  text.trim().isEmpty ? 'Enter a note first' : null,
              onSaved: (text) => setState(() => saved = text),
            ),
            Row(
              spacing: 24,
              children: [
                Button(onPressed: save, child: const Text('Save')),
                Button(
                  onPressed: () => form.currentState!.reset(),
                  child: const Text('Clear'),
                ),
              ],
            ),
            if (saved.isNotEmpty) Paragraph(saved),
          ],
        ),
      ),
    ),
  );
}
