import 'package:test/test.dart';

import '../tool/widget_dependencies.dart' show Probe, uiPath;

void main() {
  test('dependency paths stop at replacements and handle cycles', () {
    final root = Probe('Root', 'root.dart', false, 1);
    final page = Probe('Page', 'page.dart', false, 1);
    final native = Probe('Native', 'native.dart', false, 1);
    final graph = {
      for (final p in [root, page, native]) p.name: p,
    };
    root.missingWidgets.add('Page');
    root.matchedWidgets.add('Native');
    page.missingWidgets.add('Root');
    native.dependencies['dart:ui'] = {'Color'};
    expect(uiPath(root, graph), isEmpty);
    page.missingWidgets.add('Native');
    expect(uiPath(root, graph), ['Root', 'Page', 'Native', 'dart:ui.Color']);
    root.dependencies['dart:ui'] = {'Size'};
    expect(uiPath(root, graph), ['Root', 'dart:ui.Size']);
  });
}
