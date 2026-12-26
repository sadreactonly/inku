import 'dart:typed_data';
import 'package:ink_codex/app.dart';
import 'package:ink_codex/bridge.dart';
import 'package:ink_codex/reader.dart';
import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

void main() {
  test('code keeps whitespace, long lines and message boundaries', () {
    final pages = paginate([
      {'role': 'user', 'text': '# Question'},
      {'role': 'assistant', 'text': '```dart\n  int i;\n${"x" * 1000}\n```'},
    ]);
    expect(pages.first.last.text, 'Question');
    expect(pages[1][2].text, '  int i;');
    expect(
      pages
          .expand((p) => p)
          .where((l) => l.kind == Kind.code)
          .map((l) => l.text)
          .join(),
      '  int i;${"x" * 1000}',
    );
    expect(pages.every((p) => p.length <= pageSize), isTrue);
  });
  test('browse, type, send once and receive a completed turn', () async {
    final calls = <Json>[];
    Future<Json> request(Json body) async {
      calls.add(body);
      if (body['action'] == 'list')
        return {
          'threads': [
            {'id': 'a', 'title': 'First', 'project': 'Ink'},
          ],
        };
      if (body['action'] == 'send') return {'turn': 'b'};
      return {
        'last': calls.length == 2 ? 'a' : 'b',
        'status': calls.length == 4 ? 'inProgress' : 'completed',
        'messages': [
          {'role': 'assistant', 'text': 'Hello'},
        ],
      };
    }

    final tree = InkTree(
      Navigator(home: Inbox(request)),
      1272,
      1696,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(1272 * 1696);
    Future<void> frame() async {
      tree.draw(pixels);
      await Future<void>.delayed(Duration.zero);
      tree.draw(pixels);
    }

    Future<void> tap(int x, int y) async {
      tree.tap(x, y);
      await frame();
    }

    await frame();
    await tap(200, 580);
    expect(calls.last['action'], 'read');
    await tap(200, 1570);
    await tap(155, 702);
    await tap(900, 1050);
    await tap(1140, 1570);
    expect(calls.map((c) => c['action']), ['list', 'read', 'send', 'read']);
    expect(calls[2]['nonce'], matches(RegExp('^[a-f0-9]{32}\$')));
    expect(calls[2]['last'], 'a');
    expect(calls[2]['text'], isNotEmpty);
    await tap(1140, 1570);
    await Future<void>.delayed(const Duration(milliseconds: 4200));
    await frame();
    expect(calls.length, 5);
    expect(calls.last['action'], 'read');
  });
}
