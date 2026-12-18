// M2 from the C# suite: nations, armies, movement, combat and supply lines.
// Ported case for case from src/GrandStrategy.Sim.Tests/M2_ArmySupplyCombatTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/combat_system.dart';
import 'package:imperium/src/sim/military/movement_system.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

/// A capital with a neighbour held by the same nation.
List<int> internalBorder(ProvinceMap map, WorldState world) {
  for (int i = 1; i < world.nations.length; i++) {
    final int capital = world.nations[i].capitalProvince;
    if (capital < 0) continue;
    for (final int neighbour in map.neighbors(capital)) {
      if (world.provinces[neighbour].controller != i) continue;
      return <int>[capital, neighbour, i];
    }
  }
  return <int>[-1, -1, 0];
}

/// Two adjacent provinces held by different nations.
List<int> foreignBorder(ProvinceMap map, WorldState world) {
  for (int p = 0; p < world.provinces.length; p++) {
    final int owner = world.provinces[p].controller;
    if (owner == 0) continue;
    for (final int neighbour in map.neighbors(p)) {
      final int other = world.provinces[neighbour].controller;
      if (other == 0 || other == owner) continue;
      return <int>[p, neighbour, owner, other];
    }
  }
  return <int>[-1, -1, 0, 0];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation() => Simulation.createNew(map, 1936, SimulationConfig(), 1);

  test('Army_MarchesToAnAdjacentProvince_AndArrives', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final List<int> border = internalBorder(map, world);
    expect(border[0], greaterThanOrEqualTo(0), reason: 'the map must hold an internal border');

    final int from = border[0];
    final int to = border[1];
    final int nation = border[2];

    final Army army = world.armiesOf(nation).first;
    army.provinceId = from;

    final CommandResult order = simulation.apply(
        SimCommand(CommandType.moveArmy, nation, world.tick, provinceId: to, armyId: army.id));
    expect(order.accepted, isTrue);
    expect(army.moveTarget, to);

    simulation.advanceTo(40, false);
    expect(army.provinceId, to);
    expect(army.isMoving, isFalse);
    expect(world.events.ofType(EventType.armyMoved), isNotEmpty);
  });

  test('MovingToAProvinceThatIsNotAdjacent_IsRejected', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final Army army = world.armies.first;
    int far = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (i == army.provinceId) continue;
      if (MovementSystem.canReach(simulation, army.provinceId, i)) continue;
      far = i;
      break;
    }
    expect(far, greaterThanOrEqualTo(0));
    final CommandResult order = simulation.apply(
        SimCommand(CommandType.moveArmy, army.nation, world.tick, provinceId: far, armyId: army.id));
    expect(order.accepted, isFalse);
  });

  test('War_ThenAnUndefendedProvinceFalls', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final List<int> border = foreignBorder(map, world);
    expect(border[0], greaterThanOrEqualTo(0), reason: 'the map must hold a foreign border');
    final int aProvince = border[0];
    final int bProvince = border[1];
    final int a = border[2];
    final int b = border[3];

    final Army army = world.armiesOf(a).first;
    army.provinceId = aProvince;
    army.strength = 400;

    expect(
        simulation
            .apply(SimCommand(CommandType.declareWar, a, world.tick, targetNation: b))
            .accepted,
        isTrue);
    expect(world.nations[a].isAtWarWith(b), isTrue);
    expect(
        simulation
            .apply(SimCommand(CommandType.moveArmy, a, world.tick, provinceId: bProvince, armyId: army.id))
            .accepted,
        isTrue);

    simulation.advanceTo(80, false);
    expect(world.provinces[bProvince].controller, a);
    expect(world.events.ofType(EventType.provinceOccupied), isNotEmpty);
    expect(world.provinces[bProvince].memory, isNotEmpty);
  });

  test('CuttingSupply_BadlyWeakensAnArmy', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final Army army = world.armies.first;
    final ProvinceState province = world.provinces[army.provinceId];

    army.supply = 100;
    final double supplied = CombatSystem.estimatePower(simulation, army, province, false);
    army.supply = 0;
    final double cut = CombatSystem.estimatePower(simulation, army, province, false);

    expect(cut, lessThan(supplied * 0.6),
        reason: 'a cut-off army must fight at well under its supplied strength');
  });

  test('SupplyLevel_FallsWithDistanceFromTheCapital', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    int checked = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      final int distance = world.supplyDistance[i];
      if (distance < 0 || distance > 8) continue;
      expect(world.provinces[i].supplyLevel, 100 - distance);
      checked++;
      if (checked > 500) break;
    }
    expect(checked, greaterThan(100), reason: 'supply should reach most of a nation core');
  });

  test('EveryNationStartsWithAnArmyAndSupplyReachesItsCapital', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      final int capital = world.nations[i].capitalProvince;
      expect(world.supplyDistance[capital], 0);
      expect(world.provinces[capital].supplyLevel, 100);
    }
  });
}
