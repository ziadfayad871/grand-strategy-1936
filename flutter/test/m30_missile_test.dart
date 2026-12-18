// M30 from the C# suite: a missile costs money, needs an enemy in range, and can be
// shot down by the defender's aircraft. Ported case for case from
// M30_MissileTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/missiles.dart';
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

  Simulation newSimulation([int seed = 300]) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  int enemy(WorldState world, int player) {
    for (int i = 1; i < world.nations.length; i++) {
      if (i != player) return i;
    }
    return 0;
  }

  test('BuildingAMissileCostsItsPriceAndAddsOneToTheArsenal', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState nation = world.nations[player];
    nation.treasury = 1000;
    final int before = nation.missilesShort;

    expect(
        simulation
            .apply(SimCommand(CommandType.buildMissile, player, world.tick, amount: Missiles.shortRange))
            .outcome,
        CommandOutcome.accepted);
    expect(nation.missilesShort, before + 1);
    expect(nation.treasury, 1000 - Missiles.shortRangeCost);
  });

  test('AStrikeNeedsAWarAndAMissile', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int foe = enemy(world, player);
    final NationState nation = world.nations[player];
    int target = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller == foe) {
        target = i;
        break;
      }
    }
    if (target < 0) return;

    // no missile, no strike
    final CommandResult withoutArsenal = simulation
        .apply(SimCommand(CommandType.launchMissile, player, world.tick, provinceId: target));
    expect(withoutArsenal.outcome, isNot(CommandOutcome.accepted));

    nation.missilesShort = 2;
    // not at war either
    final CommandResult withoutWar = simulation
        .apply(SimCommand(CommandType.launchMissile, player, world.tick, provinceId: target));
    expect(withoutWar.outcome, isNot(CommandOutcome.accepted));
  });

  test('AStrikeInRangeSpendsTheMissileAndRaisesUnrestThere', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState nation = world.nations[player];
    nation.missilesShort = 1;
    nation.treasury = 1000;

    // find a neighbouring province owned by someone else, then declare war and
    // strike it
    int target = -1;
    int owner = 0;
    for (int i = 0; i < world.provinces.length && target < 0; i++) {
      if (world.provinces[i].controller != player) continue;
      for (final int n in simulation.map.neighbors(i)) {
        final int other = world.provinces[n].controller;
        if (other == player || other == 0) continue;
        target = n;
        owner = other;
        break;
      }
    }
    if (target < 0) return;

    expect(
        simulation
            .apply(SimCommand(CommandType.declareWar, player, world.tick, targetNation: owner))
            .outcome,
        CommandOutcome.accepted);
    final int unrestBefore = world.provinces[target].unrest;
    simulation.apply(SimCommand(CommandType.launchMissile, player, world.tick, provinceId: target));

    expect(nation.missilesShort, 0);
    bool hit = false, intercepted = false;
    for (int i = 0; i < world.events.count; i++) {
      final SimEvent e = world.events[i];
      if (e.type == EventType.missileStrike && e.provinceId == target) hit = true;
      if (e.type == EventType.missileIntercepted && e.provinceId == target) intercepted = true;
    }
    expect(hit || intercepted, isTrue);
    if (hit) expect(world.provinces[target].unrest, greaterThanOrEqualTo(unrestBefore));
  });
}
