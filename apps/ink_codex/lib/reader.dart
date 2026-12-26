import 'dart:math';
import 'package:ink_ui/ink.dart';
import 'bridge.dart';

enum Kind { author, heading, body, code, quote }

typedef Line = ({String text, Kind kind});
const pageSize = 17;

List<List<Line>> paginate(List messages) {
  final pages = <List<Line>>[];
  for (final message in messages.cast<Json>()) {
    final name = message['role'] == 'user' ? 'You' : 'Codex';
    var lines = <Line>[];
    void add(String text, Kind kind) {
      if (lines.isEmpty || lines.length >= pageSize) {
        lines = [
          (
            text: lines.isEmpty ? name : '$name   /   continued',
            kind: Kind.author,
          ),
        ];
        pages.add(lines);
      }
      lines.add((text: text, kind: kind));
    }

    bool code = false;
    for (var raw in (message['text'] as String).split('\n')) {
      if (raw.trimLeft().startsWith('```')) {
        code = !code;
        if (code)
          add('CODE   ' + raw.trimLeft().substring(3).trim(), Kind.heading);
        continue;
      }
      var kind = code ? Kind.code : Kind.body;
      if (!code) {
        raw = raw.trim();
        if (raw.isEmpty) continue;
        if (RegExp(r'^#{1,6} ').hasMatch(raw)) {
          kind = Kind.heading;
          raw = raw.substring(raw.indexOf(' ') + 1);
        } else if (raw.startsWith('> ')) {
          kind = Kind.quote;
          raw = raw.substring(2);
        }
        raw = raw
            .replaceFirst(RegExp(r'^[-*] '), '• ')
            .replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => m[1]!)
            .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m[1]!)
            .replaceAllMapped(
              RegExp(r'\[([^\]]+)\]\(([^)]+)\)'),
              (m) => '${m[1]} (${m[2]})',
            );
      }
      final chars = raw.replaceAll('\t', '    ').runes.toList();
      for (int i = 0; i < chars.length;) {
        var end = min(i + (code ? 49 : 42), chars.length);
        if (!code && end < chars.length) {
          for (var j = end; j > i + 18; j--) {
            if (chars[j] == 32) {
              end = j;
              break;
            }
          }
        }
        add(String.fromCharCodes(chars, i, end), kind);
        i = end;
        if (!code && i < chars.length && chars[i] == 32) i++;
      }
      if (code && chars.isEmpty) add('', Kind.code);
    }
  }
  return pages;
}

Widget renderLine(Line line) {
  final kind = line.kind;
  final banner = kind == Kind.author;
  return Container(
    width: 1176,
    height: 60,
    background: banner
        ? 0
        : kind == Kind.code
        ? 226
        : kind == Kind.quote
        ? 242
        : 255,
    padding: EdgeInsets.symmetric(horizontal: 14),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        line.text,
        textAlign: TextAlign.left,
        style: TextStyle(
          fontSize: kind == Kind.code
              ? 34
              : kind == Kind.heading
              ? 47
              : 41,
          color: banner ? 255 : 0,
        ),
      ),
    ),
  );
}
