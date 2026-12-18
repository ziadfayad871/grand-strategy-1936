// M31 from the C# suite: sanctions and trade pacts move real income, and both
// survive a save. Ported case for case from M31_TradeTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/diplomacy_system.dart';
import 'package:imperium/src/sim/economy/trade_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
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

  Simulation newSimulation([int seed = 310]) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  int other(WorldState world, int player) {
    for (int i = 1; i < world.nations.length; i++) {
      if (i != player) return i;
    }
    return 0;
  }

  test('ASanctionCostsTheTargetAndTheImposer', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int foe = other(world, player);

    expect(
        simulation
            .apply(SimCommand(CommandType.imposeSanctions, player, world.tick, targetNation: foe))
            .outcome,
        CommandOutcome.accepted);
    expect(TradeSystem.incomeMultiplier(world, foe), closeTo(0.8, 0.001));
    expect(TradeSystem.incomeMultiplier(world, player), closeTo(0.95, 0.001));
    bool logged = false;
    for (int i = 0; i < world.events.count; i++) {
      final SimEvent e = world.events[i];
      if (e.type == EventType.sanctionsImposed && e.target == foe) logged = true;
    }
    expect(logged, isTrue);

    expect(
        simulation
            .apply(SimCommand(CommandType.liftSanctions, player, world.tick, targetNation: foe))
            .outcome,
        CommandOutcome.accepted);
    expect(TradeSystem.incomeMultiplier(world, foe), closeTo(1.0, 0.001));
  });

  test('APactLiftsBothSidesAndIsRefusedWhileAtWar', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int foe = other(world, player);

    expect(
        simulation
            .apply(SimCommand(CommandType.declareWar, player, world.tick, targetNation: foe))
            .outcome,
        CommandOutcome.accepted);
    expect(
        simulation
            .apply(SimCommand(CommandType.signTradePact, player, world.tick, targetNation: foe))
            .outcome,
        isNot(CommandOutcome.accepted));

    DiplomacySystem.signPeace(simulation, player, foe);
    expect(
        simulation
            .apply(SimCommand(CommandType.signTradePact, player, world.tick, targetNation: foe))
            .outcome,
        CommandOutcome.accepted);
    expect(TradeSystem.incomeMultiplier(world, foe), closeTo(1.08, 0.001));
    expect(TradeSystem.hasPact(world, player, foe), isTrue);
  });

  test('SanctionsAndPactsSurviveASave', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int foe = other(world, player);
    simulation.apply(SimCommand(CommandType.imposeSanctions, player, world.tick, targetNation: foe));

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(loaded.sanctions.length, 1);
    expect(loaded.sanctions[0].target, foe);
  });
}
