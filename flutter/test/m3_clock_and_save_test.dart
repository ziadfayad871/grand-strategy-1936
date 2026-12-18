// M3 from the C# suite: the clock, the speed, the auto-pause, and saving anywhere.
// Ported case for case from src/GrandStrategy.Sim.Tests/M3_ClockAndSaveTests.cs so
// the two engines are held to the same behaviour.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation({int seed = 1936, int playerNation = 1}) =>
      Simulation.createNew(map, seed, SimulationConfig(), playerNation);

  test('PauseAndResume_AreCommandsThatEmitEvents', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;

    expect(simulation.apply(SimCommand(CommandType.pauseClock, player, 0)).accepted, isTrue);
    expect(world.paused, isTrue);
    expect(simulation.apply(SimCommand(CommandType.resumeClock, player, 0)).accepted, isTrue);
    expect(world.paused, isFalse);

    expect(world.events.ofType(EventType.clockPaused).length, 1);
    expect(world.events.ofType(EventType.clockResumed).length, 1);
  });

  test('Speed_IsBoundedBetweenOneAndFive', () {
    final Simulation simulation = newSimulation();
    final int player = simulation.world.playerNation;
    expect(
        simulation
            .apply(SimCommand(CommandType.setSpeed, player, 0, amount: 4))
            .accepted,
        isTrue);
    expect(simulation.world.speed, 4);
    expect(
        simulation
            .apply(SimCommand(CommandType.setSpeed, player, 0, amount: 9))
            .accepted,
        isFalse);
  });

  test('WarDeclaredOnThePlayer_AutoPausesTheClock', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    int enemy = 0;
    for (int i = 1; i < world.nations.length; i++) {
      if (i == player) continue;
      enemy = i;
      break;
    }

    final int tickAtWar = world.tick;
    expect(
        simulation
            .apply(SimCommand(CommandType.declareWar, enemy, world.tick, targetNation: player))
            .accepted,
        isTrue);
    expect(world.paused, isTrue,
        reason: 'a war declared on the player must stop the clock before time moves');

    final int simulated = simulation.advanceTo(tickAtWar + 48);
    expect(simulated, 0);
    expect(world.tick, tickAtWar);

    expect(simulation.apply(SimCommand(CommandType.resumeClock, player, 0)).accepted, isTrue);
    expect(simulation.advanceTo(tickAtWar + 48), greaterThan(0),
        reason: 'resuming the clock lets time move again');
  });

  test('SavingAnywhere_RestoresTheSameFuture', () {
    final Simulation original =
        Simulation.createNew(map, 99, SimulationConfig(), 1);
    original.advanceTo(300, false);

    final Uint8List save = original.save();
    final Simulation restored = Simulation.load(save, map, SimulationConfig());

    original.advanceTo(450, false);
    restored.advanceTo(450, false);

    expect(restored.save(), original.save());
    expect(restored.world.tick, 450);
  });

  test('TheClockAdvancesByGameTimeOnly_NotByWallClock', () {
    final Simulation first = newSimulation(seed: 5);
    final Simulation second = newSimulation(seed: 5);
    first.advanceTo(240, false);
    second.advanceTo(240, false);
    expect(second.save(), first.save());
  });
}
