// Where a month of game time goes. Run from flutter/: dart run tool/benchmark_month.dart
import 'dart:io';

import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/sim/simulation.dart';

double monthMs({void Function(Simulation)? tweak}) {
  final bytes = File('assets/maps/world-2026.gsmap').readAsBytesSync();
  final bridge = GameBridge(bytes)..newGame('EGY', false, 1);
  final Simulation sim = bridge.simulation!;
  tweak?.call(sim);
  sim.world.paused = false;
  final Stopwatch watch = Stopwatch()..start();
  sim.advanceTo(GameTime.ticksPerMonth, false);
  watch.stop();
  return watch.elapsedMicroseconds / 1000.0;
}

void main() {
  double best(String label, {void Function(Simulation)? tweak}) {
    double low = double.infinity;
    for (int i = 0; i < 3; i++) {
      final double ms = monthMs(tweak: tweak);
      if (ms < low) low = ms;
    }
    print('$label: ${low.toStringAsFixed(0)} ms');
    return low;
  }

  best('baseline');
  best('no AI decisions', tweak: (s) => s.config.aiDecisionTicks = 100000);
  best('no supply recalc', tweak: (s) => s.config.supplyRecalcTicks = 100000);
  best('no situation checks', tweak: (s) => s.config.situationCheckTicks = 100000);
  best('no monthly economy', tweak: (s) => s.config.economyTicks = 100000);
  best('no AI and no economy', tweak: (s) {
    s.config.aiDecisionTicks = 100000;
    s.config.economyTicks = 100000;
  });
}
