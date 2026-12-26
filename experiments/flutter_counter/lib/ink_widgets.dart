import 'package:flutter/widgets.dart';

const inkBlack = Color(0xff000000);
const inkWhite = Color(0xffffffff);

class InkLabel extends StatelessWidget {
  const InkLabel(this.text, [this.size = 48, this.inverted = false]);
  final String text;
  final double size;
  final bool inverted;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    style: TextStyle(
      fontFamily: 'Roboto',
      fontSize: size,
      height: 1,
      color: inverted ? inkWhite : inkBlack,
    ),
  );
}

// A single tap produces one state change without a ripple or fade.
class InkButton extends StatelessWidget {
  const InkButton(
    this.title,
    this.action, {
    super.key,
    this.size = 48,
    this.filled = false,
    this.dark = false,
  });
  final String title;
  final VoidCallback action;
  final double size;
  final bool filled, dark;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: action,
    child: Container(
      width: 320,
      height: size == 96 ? 176 : 144,
      decoration: BoxDecoration(
        color: filled != dark ? inkBlack : inkWhite,
        border: Border.all(color: dark ? inkWhite : inkBlack, width: 5),
      ),
      alignment: Alignment.center,
      child: InkLabel(title, size, filled != dark),
    ),
  );
}
