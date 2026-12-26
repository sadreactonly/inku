import 'dart:async';
import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:ink_ui/src/kindle.dart' show runInputLoop;
import 'package:test/test.dart';

import '../example/gallery.dart' show Library;
import 'lifecycle_test.dart' show Host, HostState;

void main() {
  test('one input wait survives redraws, then a tap and async close', () async {
    final pixels = Uint8List(16);
    late HostState host;
    late void Function() signal;
    var reads = 0, arms = 0, taps = 0, frames = 0;
    Widget box(int gray) => GestureDetector(
      onTap: () => taps++,
      child: Container(width: 4, height: 4, background: gray),
    );
    final tree = InkTree(Host((s) => host = s, box(1)), 4, 4, Uint8List(1024));
    addTearDown(tree.dispose);
    final done = runInputLoop(
      tree,
      pixels,
      () => ++reads == 2 ? 0 : -3,
      (_) => frames++,
      polling: true,
      arm: (ready) {
        arms++;
        signal = ready;
      },
    );
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect((reads, arms, frames), (1, 1, 1));
    host.setState(() => host.child = box(2));
    host.setState(() => host.child = box(3));
    await Future<void>.delayed(Duration.zero);
    expect((reads, arms, frames, pixels.first), (1, 1, 2, 3));
    signal();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect((reads, arms, taps), (3, 2, 1));
    host.context.close();
    await done.timeout(const Duration(seconds: 1));
  });

  test(
    'short animation tails schedule a positive timer in both directions',
    () {
      final delays = <Duration>[];
      final controller = AnimationController(
        duration: const Duration(milliseconds: 10),
        value: 0.95,
      );
      addTearDown(controller.dispose);
      runZoned(
        () {
          controller.forward();
          controller.reverse();
          controller.stop();
        },
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, callback) {
            delays.add(duration);
            return parent.createTimer(zone, duration, callback);
          },
        ),
      );
      expect(delays, [
        const Duration(milliseconds: 1),
        const Duration(milliseconds: 10),
      ]);
      expect(controller.isAnimating, isFalse);
    },
  );

  test(
    'queued taps yield to a scheduled close before the next input',
    () async {
      var taps = 0;
      final tree = InkTree(
        Builder(
          builder: (context) => GestureDetector(
            onTap: () {
              taps++;
              Timer.run(context.close);
            },
            child: const SizedBox(width: 4, height: 4),
          ),
        ),
        4,
        4,
        Uint8List(1024),
      );
      addTearDown(tree.dispose);
      var reads = 0;
      await runInputLoop(
        tree,
        Uint8List(16),
        () => ++reads <= 2 ? 0 : -1,
        (_) {},
        polling: true,
      );
      expect(taps, 1);
      expect(reads, 1);
      expect(tree.closed, isTrue);
    },
  );

  test('stale futures are ignored and errors reach the builder', () async {
    final first = Completer<int>(), second = Completer<int>();
    late HostState host;
    late AsyncSnapshot<int> latest;
    Widget build(Future<int> future) => FutureBuilder<int>(
      future: future,
      builder: (_, snapshot) {
        latest = snapshot;
        return const SizedBox();
      },
    );
    final tree = InkTree(
      Host((s) => host = s, build(first.future)),
      1,
      1,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(1);
    tree.draw(pixels);
    host.setState(() => host.child = build(second.future));
    tree.draw(pixels);
    first.complete(42);
    await Future<void>.delayed(Duration.zero);
    tree.draw(pixels);
    expect(latest.connectionState, ConnectionState.waiting);
    second.completeError(StateError('failed'));
    await Future<void>.delayed(Duration.zero);
    tree.draw(pixels);
    expect(latest.hasError, isTrue);
    expect(latest.connectionState, ConnectionState.done);
  });

  test('stream delivers updates and cancels when unmounted', () async {
    final events = StreamController<int>();
    final tree = InkTree(
      StreamBuilder<int>(
        stream: events.stream,
        builder: (_, snapshot) =>
            Container(width: 1, height: 1, background: snapshot.data ?? 0),
      ),
      1,
      1,
      Uint8List(1024),
    );
    final pixels = Uint8List(1);
    tree.draw(pixels);
    events.add(80);
    await Future<void>.delayed(Duration.zero);
    tree.draw(pixels);
    expect(pixels.single, 80);
    tree.dispose();
    expect(events.hasListener, isFalse);
    await events.close();
  });

  test('gallery opens a session, goes back, then closes', () {
    final tree = InkTree(
      const Navigator(home: Library()),
      1272,
      1696,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final pixels = Uint8List(1272 * 1696);
    tree.draw(pixels);
    tree.tap(100, 280);
    expect(tree.draw(pixels), isNotNull);
    tree.tap(1000, 100);
    expect(tree.closed, isFalse);
    expect(tree.draw(pixels), isNotNull);
    tree.tap(1000, 100);
    expect(tree.closed, isTrue);
  });
}
