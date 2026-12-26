import 'package:ink_codex/app.dart';
import 'package:ink_codex/bridge.dart';
import 'package:ink_ui/ink.dart';

void main() {
  final bridge = Bridge();
  runApp(Navigator(home: Inbox(bridge.request))).whenComplete(bridge.close);
}
