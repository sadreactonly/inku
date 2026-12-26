import 'package:ink_ui/ink.dart';
import '../../experiments/flutter_counter/lib/book.dart';

void main() => runApp(const InkReader());

class InkReader extends StatefulWidget {
  const InkReader({super.key});
  @override
  State<InkReader> createState() => _ReaderState();
}

class _ReaderState extends State<InkReader> {
  final book = Book();

  @override
  Widget build(BuildContext context) {
    final labels = book.labels;
    return Scaffold(
      title: book.title,
      dark: book.dark,
      body: Padding(
        padding: EdgeInsets.symmetric(horizontal: 64, vertical: 24),
        child: Column(
          children: [
            SizedBox(
              width: 1144,
              height: 1096,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in book.page.lines)
                    SizedBox(
                      width: 1144,
                      height: book.lineHeight,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          line,
                          fontSize: (book.size * book.ratio).round(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (final start in [0, 3])
              SizedBox(
                height: 160,
                child: Row(
                  spacing: 72,
                  children: [
                    for (int i = start; i < start + 3; i++)
                      Button(
                        filled: i == 1 && book.marked,
                        onPressed: () => setState(() => book.act(i)),
                        child: Text(labels[i], fontSize: 44),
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
