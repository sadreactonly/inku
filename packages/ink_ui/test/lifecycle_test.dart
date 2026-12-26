import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:test/test.dart';

class Host extends StatefulWidget {
  const Host(this.ready, this.initial);
  final void Function(HostState) ready;
  final Widget initial;

  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  late Widget child;

  @override
  void initState() {
    child = widget.initial;
    widget.ready(this);
  }

  @override
  Widget build(BuildContext context) => child;
}

class Item extends StatefulWidget {
  const Item(this.label, this.log, {this.ready, this.fail = false, super.key});
  final String label;
  final List<String> log;
  final void Function(ItemState)? ready;
  final bool fail;

  @override
  State<Item> createState() => ItemState();
}

class AlternateItem extends Item {
  const AlternateItem(super.label, super.log, {super.key});
}

class ItemState extends State<Item> {
  @override
  void initState() {
    expect(mounted, isTrue);
    expect(context, isA<BuildContext>());
    widget.log.add('init ${widget.label}');
    widget.ready?.call(this);
  }

  @override
  void didUpdateWidget(Item oldWidget) {
    widget.log.add('update ${oldWidget.label} -> ${widget.label}');
  }

  @override
  Widget build(BuildContext context) {
    widget.log.add('build ${widget.label}');
    if (widget.fail) setState(() => fail('invalid callback ran'));
    return const SizedBox(width: 10, height: 10);
  }

  @override
  void dispose() {
    expect(
      () => setState(() => fail('dispose callback ran')),
      throwsStateError,
    );
    widget.log.add('dispose ${widget.label}');
  }
}

void main() {
  late List<String> log;
  late HostState host;
  final pixels = Uint8List(100 * 100);

  setUp(() => log = []);

  InkTree start(Widget initial) {
    final tree = InkTree(
      Host((state) => host = state, initial),
      100,
      100,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    tree.draw(pixels);
    return tree;
  }

  test(
    'local keys survive reorder and update while unkeyed items use position',
    () {
      const a = ValueKey('a');
      final b = Item('b', log, key: 'b');
      final tree = start(
        Row(
          children: [
            Item('a', log, key: a),
            Item('u', log),
            b,
          ],
        ),
      );
      expect(log, [
        'init a',
        'build a',
        'init u',
        'build u',
        'init b',
        'build b',
      ]);
      log.clear();

      host.setState(
        () => host.child = Row(
          children: [
            b,
            Item('updated', log),
            Item('a2', log, key: a),
          ],
        ),
      );
      expect(tree.draw(pixels), isNull);
      expect(log, [
        'build b',
        'update u -> updated',
        'build updated',
        'update a -> a2',
        'build a2',
      ]);
      log.clear();

      host.setState(
        () => host.child = Row(
          children: [
            const SizedBox(width: 1),
            AlternateItem('different type', log, key: a),
            Item('new key', log, key: 'c'),
          ],
        ),
      );
      tree.draw(pixels);
      expect(log, [
        'dispose a2',
        'init different type',
        'build different type',
        'init new key',
        'build new key',
        'dispose b',
        'dispose updated',
      ]);
      log.clear();
      tree.dispose();
      tree.dispose();
      expect(log, ['dispose different type', 'dispose new key']);
    },
  );

  test('duplicate keys fail before updating siblings and clean up', () {
    final tree = start(Row(children: [Item('first', log, key: 1)]));
    log.clear();
    host.setState(
      () => host.child = Row(
        children: [
          Item('updated', log, key: 1),
          Item('duplicate', log, key: 1),
        ],
      ),
    );
    expect(() => tree.draw(pixels), throwsStateError);
    expect(log, ['dispose first']);
    expect(tree.closed, isTrue);
  });

  test(
    'flex builds once in declaration order and coalesces dirty child updates',
    () {
      late ItemState child;
      final tree = start(
        Column(
          children: [
            Expanded(child: Item('flex', log, ready: (value) => child = value)),
            Item('fixed', log),
          ],
        ),
      );
      expect(log, ['init flex', 'build flex', 'init fixed', 'build fixed']);
      log.clear();
      child.setState(() {});
      child.setState(() {});
      expect(log, isEmpty);
      expect(tree.draw(pixels), isNull);
      expect(log, ['build flex', 'build fixed']);
      tree.dispose();
      expect(child.mounted, isFalse);
      expect(
        () => child.setState(() => fail('unmounted callback ran')),
        throwsStateError,
      );
    },
  );

  test('disposes descendants before parents even if a child throws', () {
    final tree = start(_DisposalParent(log));
    expect(tree.dispose, throwsStateError);
    expect(log, ['first', 'second', 'parent']);
    tree.dispose();
    expect(log, hasLength(3));
  });

  test('rejects setState during build and disposes the mounted tree', () {
    final tree = start(Item('ok', log));
    host.setState(() => host.child = Item('invalid', log, fail: true));
    expect(() => tree.draw(pixels), throwsStateError);
    expect(log.last, 'dispose invalid');
    expect(host.mounted, isFalse);
  });
}

class _DisposalParent extends StatefulWidget {
  const _DisposalParent(this.log);
  final List<String> log;

  @override
  State<_DisposalParent> createState() => _DisposalParentState();
}

class _DisposalParentState extends State<_DisposalParent> {
  @override
  Widget build(BuildContext context) => Row(
    children: [
      _DisposalChild(() {
        widget.log.add('first');
        throw StateError('dispose failed');
      }),
      _DisposalChild(() => widget.log.add('second')),
    ],
  );

  @override
  void dispose() => widget.log.add('parent');
}

class _DisposalChild extends StatefulWidget {
  const _DisposalChild(this.cleanup);
  final void Function() cleanup;
  @override
  State<_DisposalChild> createState() => _DisposalChildState();
}

class _DisposalChildState extends State<_DisposalChild> {
  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  void dispose() => widget.cleanup();
}
