import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/core/game_time.dart';

Future<void> main() async {
  final bytes = File('assets/maps/world-2026.gsmap').readAsBytesSync();
  for (var i = 0; i < 6; i++) {
    final bridge = GameBridge(bytes)..newGame('EGY', false, 1);
    final sw = Stopwatch()..start();
    final reply = bridge.tick(GameTime.ticksPerMonth);
    final legacy = sw.elapsedMicroseconds;
    bridge.newGame('EGY', false, 1);
    final sim = bridge.simulation!;
    sim.world.paused = false;
    sw.reset();
    final count = sim.advanceTo(GameTime.ticksPerMonth, false);
    final engine = sw.elapsedMicroseconds;
    print('digest ${sha256.convert(sim.save())}');
    bridge.newGame('EGY', false, 1);
    sw.reset();
    final turn = bridge.advanceMonth();
    final dispatch = sw.elapsedMicroseconds;
    await turn;
    final total = sw.elapsedMicroseconds;
    print('isolate submit ${dispatch / 1000} ms, finished ${total / 1000} ms');
    print(
      'legacy ${reply['state']['simulated']} ticks ${legacy / 1000} ms; engine $count ticks ${engine / 1000} ms; ${sim.map.provinceCount} provinces',
    );
  }
}
