import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'ink_widgets.dart';
import 'book.dart';

void main() => runApp(
  const Directionality(textDirection: TextDirection.ltr, child: Reader()),
);

class Reader extends StatefulWidget {
  const Reader({super.key});
  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> {
  final book = Book();
  Color get ink => Color(book.dark ? 0xffffffff : 0xff000000);
  Color get paper => Color(book.dark ? 0xff000000 : 0xffffffff);
  Widget label(String text, double size) => InkLabel(text, size, book.dark);
  Widget button(String title, VoidCallback action, {bool filled = false}) =>
      InkButton(title, action, size: 38, filled: filled, dark: book.dark);
  @override
  Widget build(BuildContext context) {
    final labels = book.labels;
    return ColoredBox(
      color: paper,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 64),
        child: Column(
          children: [
            SizedBox(
              height: 228,
              child: Row(
                children: [
                  label(book.title, 41),
                  const Spacer(),
                  button(
                    'Close',
                    () => const MethodChannel(
                      'kindle',
                    ).invokeMethod<void>('close'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 4,
              width: double.infinity,
              child: ColoredBox(color: ink),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 1144,
              height: 1096,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in book.page.lines)
                    SizedBox(
                      height: book.lineHeight.toDouble(),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: label(line, book.size.toDouble()),
                      ),
                    ),
                ],
              ),
            ),
            for (final start in [0, 3])
              SizedBox(
                height: 160,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 72,
                  children: [
                    for (int i = start; i < start + 3; i++)
                      button(
                        labels[i],
                        () => setState(() => book.act(i)),
                        filled: i == 1 && book.marked,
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
