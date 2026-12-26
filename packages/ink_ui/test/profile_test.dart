import 'dart:typed_data';

import 'package:ink_ui/ink.dart';
import 'package:ink_ui/src/framework.dart' show InkTree;
import 'package:ink_ui/src/kindle.dart' show runInputLoop;
import 'package:ink_ui/src/profile.dart';
import 'package:test/test.dart';

import 'lifecycle_test.dart' show Host, HostState;

void main() {
  test('profiling distinguishes startup, changed and unchanged taps', () async {
    late HostState host;
    final events = <String>[];
    var cpu = 0;
    final profile = InkProfile(
      cpuMicros: () => ++cpu,
      waitForPanel: () => -1,
      log: events.add,
    );
    Widget box(int color) => Container(width: 4, height: 4, background: color);
    final tree = InkTree(
      Host(
        (s) => host = s,
        GestureDetector(
          onTap: () => host.setState(() => host.child = box(2)),
          child: box(1),
        ),
      ),
      4,
      4,
      Uint8List(1024),
    );
    addTearDown(tree.dispose);
    final points = [0, 0, -1].iterator;
    await runInputLoop(
      tree,
      Uint8List(16),
      () {
        points.moveNext();
        return points.current;
      },
      (_) {},
      polling: false,
      profile: profile,
    );
    profile.finish();
    expect(events, hasLength(4));
    expect(events.first, contains('startup_us='));
    expect(events[1], contains('tap=1 tap_submit_us='));
    expect(events[1], contains('panel_error=-1'));
    expect(events[1], contains('draw_cpu_us=1'));
    expect(events[2], 'profile tap=2 frame=none');
    expect(events.last, contains('frames=2 taps=2'));
  });
}
