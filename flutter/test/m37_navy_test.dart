// M37 from the C# suite: the sea is a place. Ships are bought, fleets sail the sea
// links, two hostile fleets in one province fight, a blockade cuts the enemy's money,
// an escort blunts it, and no army crosses water its nation does not hold. Ported
// case for case from M37_NavyTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/navy.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  int coastalOwnedBy(Simulation simulation, int nation) {
    for (int i = 0; i < simulation.world.provinces.length; i++) {
      if (simulation.world.provinces[i].controller == nation && simulation.map.provinces[i].isCoastal) {
        return i;
      }
    }
    return -1;
  }

  test('AFleetCostsTreasuryAndNeedsACoast', () {
    final Simulation simulation = newSimulation(701);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    final int coast = coastalOwnedBy(simulation, player.id);
    expect(coast, greaterThanOrEqualTo(0), reason: 'the player needs one coastal province for this test');

    final CommandResult built = simulation
        .apply(SimCommand(CommandType.buildFleet, player.id, world.tick, provinceId: coast));
    expect(built.outcome, CommandOutcome.accepted);
    expect(NavySystem.of(world, player.id).length, 1);
    expect(player.treasury, 500 - NavySystem.shipCost * NavySystem.shipsPerBuild);

    int inland = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller == player.id && !simulation.map.provinces[i].isCoastal) {
        inland = i;
        break;
      }
    }
    if (inland >= 0) {
      final CommandResult refused = simulation
          .apply(SimCommand(CommandType.buildFleet, player.id, world.tick, provinceId: inland));
      expect(refused.outcome, isNot(CommandOutcome.accepted));
    }
  });

  test('AFleetSailsAlongASeaLinkAndNotAcrossLand', () {
    final Simulation simulation = newSimulation(702);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    final int coast = coastalOwnedBy(simulation, player.id);
    simulation.apply(SimCommand(CommandType.buildFleet, player.id, world.tick, provinceId: coast));
    final Fleet fleet = NavySystem.of(world, player.id).first;
    final List<int> reach = NavySystem.reachable(simulation, coast);
    expect(reach, isNotEmpty);

    final CommandResult sail = simulation.apply(SimCommand(CommandType.moveFleet, player.id, world.tick,
        provinceId: reach.first, armyId: fleet.id));
    expect(sail.outcome, CommandOutcome.accepted);
    expect(fleet.moveTarget, reach.first);

    int inland = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (!simulation.map.provinces[i].isCoastal && !simulation.map.areAdjacent(coast, i)) {
        inland = i;
        break;
      }
    }
    if (inland >= 0) {
      final CommandResult refused = simulation.apply(SimCommand(CommandType.moveFleet, player.id, world.tick,
          provinceId: inland, armyId: fleet.id));
      expect(refused.outcome, isNot(CommandOutcome.accepted));
    }
  });

  test('TwoHostileFleetsInOneProvinceFightAndOneGoesDown', () {
    final Simulation simulation = newSimulation(703);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    NationState? other;
    for (int i = 1; i < world.nations.length; i++) {
      if (i != player.id && !world.nations[i].isDefeated) {
        other = world.nations[i];
        break;
      }
    }
    final int coast = coastalOwnedBy(simulation, player.id);
    world.fleets.add(Fleet()
      ..id = 1
      ..nation = player.id
      ..provinceId = coast
      ..ships = 20
      ..strength = 20 * NavySystem.strengthPerShip);
    world.fleets.add(Fleet()
      ..id = 2
      ..nation = other!.id
      ..provinceId = coast
      ..ships = 4
      ..strength = 4 * NavySystem.strengthPerShip);
    world.nextFleetId = 3;
    player.atWarWith.add(other.id);
    other.atWarWith.add(player.id);
    final int before = world.fleets.length;

    for (int i = 0; i < 40; i++) {
      NavySystem.tick(simulation);
    }

    expect(world.fleets.length < before || world.fleets.first.ships < 20, isTrue,
        reason: 'the fight has to cost somebody ships');
    final bool enemyAlive = world.fleets.any((Fleet f) => f.nation == other!.id);
    expect(enemyAlive, isFalse, reason: 'four hulls do not survive twenty');
  });

  test('ABlockadeCutsIncomeAndAnEscortBluntsIt', () {
    final Simulation simulation = newSimulation(704);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    NationState? enemy;
    for (int i = 1; i < world.nations.length; i++) {
      if (i != player.id && !world.nations[i].isDefeated) {
        enemy = world.nations[i];
        break;
      }
    }
    final int coast = coastalOwnedBy(simulation, player.id);
    final NationState foe = enemy!;
    player.atWarWith.add(foe.id);
    foe.atWarWith.add(player.id);

    expect(NavySystem.blockadeMultiplier(world, player.id), closeTo(1.0, 0.001));

    world.fleets.add(Fleet()
      ..id = 1
      ..nation = enemy.id
      ..provinceId = coast
      ..ships = 10
      ..strength = 20
      ..mission = FleetMission.blockade);
    final double cut = NavySystem.blockadeMultiplier(world, player.id);
    expect(cut, lessThan(1.0), reason: 'a blockader has to cost money');

    world.fleets.add(Fleet()
      ..id = 2
      ..nation = player.id
      ..provinceId = coast
      ..ships = 10
      ..strength = 20
      ..mission = FleetMission.escort);
    final double escorted = NavySystem.blockadeMultiplier(world, player.id);
    expect(escorted, greaterThan(cut), reason: 'an escort has to blunt the blockade');
    expect(escorted, lessThanOrEqualTo(1.0));
  });

  test('AnArmyCannotCrossWaterItsNationDoesNotHold', () {
    final Simulation simulation = newSimulation(705);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    int from = -1, to = -1;
    for (int i = 0; i < world.provinces.length && from < 0; i++) {
      if (world.provinces[i].controller != player.id || !simulation.map.provinces[i].isCoastal) continue;
      for (final int candidate in NavySystem.reachable(simulation, i)) {
        if (simulation.map.areAdjacent(i, candidate)) continue;
        if (world.provinces[candidate].controller == player.id) continue;
        from = i;
        to = candidate;
        break;
      }
    }
    expect(from >= 0 && to >= 0, isTrue, reason: 'the map needs one sea crossing for this test');

    final Army army = Army()
      ..id = 500
      ..nation = player.id
      ..provinceId = from
      ..strength = 10
      ..morale = 80
      ..supply = 80;
    world.armies.add(army);
    world.nextArmyId = 501;
    // the far shore belongs to someone we are fighting, so the only thing in the way
    // is the water
    NationState? enemy;
    for (int i = 1; i < world.nations.length; i++) {
      if (i != player.id && !world.nations[i].isDefeated) {
        enemy = world.nations[i];
        break;
      }
    }
    world.provinces[to].controller = enemy!.id;
    world.provinces[to].owner = enemy.id;
    player.atWarWith.add(enemy.id);
    enemy.atWarWith.add(player.id);

    final CommandResult withoutFleet = simulation
        .apply(SimCommand(CommandType.moveArmy, player.id, world.tick, provinceId: to, armyId: army.id));
    expect(withoutFleet.outcome, isNot(CommandOutcome.accepted));

    world.fleets.add(Fleet()
      ..id = 1
      ..nation = player.id
      ..provinceId = to
      ..ships = 10
      ..strength = 20);
    final CommandResult withFleet = simulation
        .apply(SimCommand(CommandType.moveArmy, player.id, world.tick, provinceId: to, armyId: army.id));
    expect(withFleet.outcome, CommandOutcome.accepted);
  });

  test('FleetsSurviveASaveAndReload', () {
    final Simulation simulation = newSimulation(706);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    final int coast = coastalOwnedBy(simulation, player.id);
    simulation.apply(SimCommand(CommandType.buildFleet, player.id, world.tick, provinceId: coast));
    final Fleet fleet = NavySystem.of(world, player.id).first;
    simulation.apply(SimCommand(CommandType.setFleetMission, player.id, world.tick,
        armyId: fleet.id, amount: FleetMission.blockade));

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(loaded.fleets.length, 1);
    expect(loaded.fleets.first.mission, FleetMission.blockade);
    expect(loaded.fleets.first.ships, fleet.ships);
    expect(loaded.nextFleetId, world.nextFleetId);
  });
}
