import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'ink_widgets.dart';

void main() => runApp(
  const Directionality(textDirection: TextDirection.ltr, child: Counter()),
);

class Counter extends StatefulWidget {
  const Counter({super.key});
  @override
  State<Counter> createState() => _CounterState();
}

class _CounterState extends State<Counter> {
  static const black = Color(0xff000000);
  static const white = Color(0xffffffff);
  int count = 0;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: white,
    child: Column(
      children: [
        SizedBox(
          height: 228,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 64),
            child: Row(
              children: [
                InkLabel('Flutter Widgets'),
                const Spacer(),
                InkButton(
                  'Close',
                  () =>
                      const MethodChannel('kindle').invokeMethod<void>('close'),
                ),
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 64),
          child: SizedBox(
            height: 4,
            width: double.infinity,
            child: ColoredBox(color: black),
          ),
        ),
        Expanded(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 72,
              children: [
                InkLabel('Counter', 56),
                InkLabel('$count', 192),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 48,
                  children: [
                    InkButton('-', () => setState(() => count--), size: 96),
                    InkButton(
                      '+',
                      () => setState(() => count++),
                      size: 96,
                      filled: true,
                    ),
                  ],
                ),
                InkButton('Reset', () => setState(() => count = 0)),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
