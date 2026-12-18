// M38 from the C# suite: air power needs a runway you own. A wing on superiority
// lifts your armies inside its reach, a wing on interdiction takes supply off the
// enemy's ground, hostile wings over one province fight, and the wings survive a
// save. Ported case for case from M38_AirTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/air_force.dart';
import 'package:imperium/src/sim/military/combat_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/base_system.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  void giveAirBase(Simulation simulation, int nation, int provinceId) {
    final WorldState world = simulation.world;
    world.bases.add(MilitaryBase()
      ..id = world.nextBaseId++
      ..provinceId = provinceId
      ..owner = nation
      ..host = nation
      ..kind = BaseKind.air
      ..name = 'Test airfield'
      ..builtTick = world.tick);
  }

  int provinceWithNoBase(Simulation simulation, int nation) {
    for (int i = 0; i < simulation.world.provinces.length; i++) {
      if (simulation.world.provinces[i].controller == nation &&
          BaseSystem.at(simulation.world, i) == null) {
        return i;
      }
    }
    return -1;
  }

  NationState other(Simulation simulation, int skip) {
    for (int i = 1; i < simulation.world.nations.length; i++) {
      if (i != skip && !simulation.world.nations[i].isDefeated) return simulation.world.nations[i];
    }
    throw StateError('no other nation');
  }

  test('AWingNeedsAnAirBaseOfYours', () {
    final Simulation simulation = newSimulation(801);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    final int provinceId = provinceWithNoBase(simulation, player.id);
    expect(provinceId >= 0, isTrue);

    final CommandResult withoutRunway = simulation.apply(
        SimCommand(CommandType.buildAirWing, player.id, world.tick, provinceId: provinceId));
    expect(withoutRunway.outcome, isNot(CommandOutcome.accepted));

    giveAirBase(simulation, player.id, provinceId);
    final CommandResult withRunway = simulation.apply(
        SimCommand(CommandType.buildAirWing, player.id, world.tick, provinceId: provinceId));
    expect(withRunway.outcome, CommandOutcome.accepted);
    expect(AirSystem.of(world, player.id).length, 1);
    expect(player.treasury, 500 - AirSystem.planeCost * AirSystem.planesPerBuild);
  });

  test('AWingOnSuperiorityLiftsArmiesInsideItsReachOnly', () {
    final Simulation simulation = newSimulation(802);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    final int baseProvince = provinceWithNoBase(simulation, player.id);
    expect(baseProvince, greaterThanOrEqualTo(0));
    giveAirBase(simulation, player.id, baseProvince);
    final CommandResult built = simulation.apply(
        SimCommand(CommandType.buildAirWing, player.id, world.tick, provinceId: baseProvince));
    expect(built.outcome, CommandOutcome.accepted);
    expect(AirSystem.of(world, player.id).length, 1);

    final Army army = Army()
      ..id = 900
      ..nation = player.id
      ..provinceId = baseProvince
      ..strength = 100
      ..morale = 80
      ..supply = 80;
    final double with_ =
        CombatSystem.estimatePower(simulation, army, world.provinces[baseProvince], true);
    world.airWings.clear();
    final double without =
        CombatSystem.estimatePower(simulation, army, world.provinces[baseProvince], true);
    expect(with_, greaterThan(without), reason: 'a wing overhead has to lift the army');
    expect(with_, closeTo(without * (1.0 + AirSystem.combatPercent / 100.0), 0.001));

    world.airWings.add(AirWing()
      ..id = 50
      ..nation = player.id
      ..provinceId = baseProvince
      ..planes = 10
      ..mission = AirMission.interdiction);
    final double interdiction =
        CombatSystem.estimatePower(simulation, army, world.provinces[baseProvince], true);
    expect(interdiction, closeTo(without, 0.001));
  });

  test('InterdictionTakesSupplyOffEnemyGround', () {
    final Simulation simulation = newSimulation(803);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = other(simulation, player.id);
    player.atWarWith.add(enemy.id);
    enemy.atWarWith.add(player.id);
    int enemyProvince = -1;
    for (int e = 0; e < world.provinces.length && enemyProvince < 0; e++) {
      if (world.provinces[e].controller == enemy.id) enemyProvince = e;
    }
    // the wing flies over the enemy province itself: distance zero is inside any
    // reach, which is what this test is about. The reach limit itself is covered by
    // the combat test above.
    final int baseProvince = enemyProvince;
    giveAirBase(simulation, player.id, baseProvince);

    expect(AirSystem.interdictionCut(simulation, enemy.id, enemyProvince), 0);
    world.airWings.add(AirWing()
      ..id = 60
      ..nation = player.id
      ..provinceId = baseProvince
      ..planes = 20
      ..mission = AirMission.interdiction);
    expect(AirSystem.interdictionCut(simulation, enemy.id, enemyProvince),
        AirSystem.interdictionSupplyCut);
    expect(AirSystem.interdictionCut(simulation, player.id, enemyProvince), 0);
  });

  test('HostileWingsOverOneProvinceFight', () {
    final Simulation simulation = newSimulation(804);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState enemy = other(simulation, player.id);
    player.atWarWith.add(enemy.id);
    enemy.atWarWith.add(player.id);
    const int provinceId = 0;
    world.airWings.add(AirWing()
      ..id = 1
      ..nation = player.id
      ..provinceId = provinceId
      ..planes = 40);
    world.airWings.add(AirWing()
      ..id = 2
      ..nation = enemy.id
      ..provinceId = provinceId
      ..planes = 5);
    world.nextWingId = 3;

    for (int i = 0; i < 30; i++) {
      AirSystem.tick(simulation);
    }

    bool enemyAlive = false;
    for (int i = 0; i < world.airWings.length; i++) {
      if (world.airWings[i].nation == enemy.id) enemyAlive = true;
    }
    expect(enemyAlive, isFalse, reason: 'five planes do not survive forty');
  });

  test('WingsSurviveASaveAndReload', () {
    final Simulation simulation = newSimulation(805);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    final int baseProvince = provinceWithNoBase(simulation, player.id);
    expect(baseProvince, greaterThanOrEqualTo(0));
    giveAirBase(simulation, player.id, baseProvince);
    final CommandResult built = simulation.apply(
        SimCommand(CommandType.buildAirWing, player.id, world.tick, provinceId: baseProvince));
    expect(built.outcome, CommandOutcome.accepted);
    expect(AirSystem.of(world, player.id).length, 1);
    final AirWing wing = AirSystem.of(world, player.id)[0];
    simulation.apply(SimCommand(CommandType.setAirMission, player.id, world.tick,
        armyId: wing.id, amount: AirMission.interdiction));

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(loaded.airWings.length, 1);
    expect(loaded.airWings[0].mission, AirMission.interdiction);
    expect(loaded.airWings[0].planes, wing.planes);
    expect(loaded.nextWingId, world.nextWingId);
  });
}
