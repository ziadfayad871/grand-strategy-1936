// M38 from the C# suite: fuel is real state. A march costs it, a dry army stops
// where it stands instead of teleporting, ground you hold fills the tank back up,
// the number survives a save, a march can be halted, a forced march trades fuel for
// time, and the router never walks through an enemy's land. Ported case for case
// from M38_FuelTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/movement_system.dart';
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

  Simulation newSimulation() => Simulation.createNew(map, 1936, SimulationConfig(), 1);

  /// A capital with a neighbour held by the same nation.
  List<int> internalBorder(WorldState world) {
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

  /// An army of the nation that holds [from], standing on [from] with a full tank.
  Army march(Simulation simulation, int from, int to) {
    final int nation = simulation.world.provinces[from].owner;
    final Army army = simulation.world.armiesOf(nation).first;
    army.provinceId = from;
    army.fuel = Army.fuelCapacity;
    expect(
        simulation
            .apply(SimCommand(CommandType.moveArmy, army.nation, simulation.world.tick,
                provinceId: to, armyId: army.id))
            .accepted,
        isTrue);
    return army;
  }

  test('AMarchCostsFuelAndTheTankDrains', () {
    final Simulation simulation = newSimulation();
    final List<int> border = internalBorder(simulation.world);
    final int from = border[0];
    final int to = border[1];
    final Army army = march(simulation, from, to);
    final int cost = simulation.config.fuelPerProvince;

    // exactly the ticks the march takes, so the refill once the army stands still
    // does not muddy the reading
    simulation.advanceTo(simulation.config.baseMoveTicksPerProvince, false);

    expect(army.provinceId, to);
    expect(army.fuel, Army.fuelCapacity - cost);
  });

  test('ADryArmyDoesNotMarch', () {
    final Simulation simulation = newSimulation();
    final List<int> border = internalBorder(simulation.world);
    final int from = border[0];
    final int to = border[1];
    final Army army = march(simulation, from, to);
    army.fuel = 0;

    simulation.advanceTo(40, false);

    expect(army.provinceId, from);
    expect(army.isMoving, isFalse);
  });

  test('StandingOnYourOwnGroundFillsTheTankBackUp', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final Army army = world.armiesOf(world.playerNation).first;
    final ProvinceState home = world.provinces[army.provinceId];
    if (home.controller != army.nation) {
      for (int i = 0; i < world.provinces.length; i++) {
        if (world.provinces[i].controller != army.nation) continue;
        army.provinceId = i;
        break;
      }
    }
    army.moveTarget = -1;
    army.fuel = 10;
    final int before = army.fuel;
    for (int t = 0; t < 10; t++) {
      simulation.advanceOneTick();
    }
    expect(army.fuel, greaterThan(before),
        reason: 'an army resting on its own ground did not refuel: ${army.fuel}');
  });

  test('FuelSurvivesASaveAndLoad', () {
    final Simulation simulation = newSimulation();
    final Army army = simulation.world.armiesOf(simulation.world.playerNation).first;
    army.fuel = 37;
    final WorldState loaded = SaveCodec.readWorld(simulation.save(), map);
    final Army? again = loaded.armyById(army.id);
    expect(again, isNotNull);
    expect(again!.fuel, 37);
  });

  test('StopHaltsTheMarchWhereItStands', () {
    final Simulation simulation = newSimulation();
    final List<int> border = internalBorder(simulation.world);
    final Army army = march(simulation, border[0], border[1]);
    final int from = army.provinceId;
    for (int t = 0; t < 5; t++) {
      simulation.advanceOneTick();
    }

    final CommandResult stop = simulation.apply(
        SimCommand(CommandType.stopArmy, army.nation, simulation.world.tick, armyId: army.id));
    expect(stop.accepted, isTrue);
    expect(army.isMoving, isFalse);
    simulation.advanceTo(60, false);
    expect(army.provinceId, from);
  });

  test('AnotherNationsArmyCannotBeStopped', () {
    final Simulation simulation = newSimulation();
    final List<int> border = internalBorder(simulation.world);
    final Army army = march(simulation, border[0], border[1]);
    final int other = army.nation == simulation.world.playerNation ? 0 : simulation.world.playerNation;
    final CommandResult stop = simulation.apply(
        SimCommand(CommandType.stopArmy, other, simulation.world.tick, armyId: army.id));
    expect(stop.accepted, isFalse);
  });

  test('AForcedMarchArrivesSoonerAndBurnsMoreFuel', () {
    int normalTicks, fastTicks, normalFuel, fastFuel;
    {
      final Simulation simulation = newSimulation();
      final List<int> border = internalBorder(simulation.world);
      final Army army = march(simulation, border[0], border[1]);
      final int start = simulation.world.tick;
      for (int t = 0; t < 200 && army.isMoving; t++) {
        simulation.advanceOneTick();
      }
      normalTicks = simulation.world.tick - start;
      normalFuel = Army.fuelCapacity - army.fuel;
    }
    {
      final Simulation simulation = newSimulation();
      final List<int> border = internalBorder(simulation.world);
      final Army army = march(simulation, border[0], border[1]);
      expect(
          simulation
              .apply(SimCommand(CommandType.setPace, army.nation, simulation.world.tick,
                  armyId: army.id, amount: 1))
              .accepted,
          isTrue);
      final int start = simulation.world.tick;
      for (int t = 0; t < 200 && army.isMoving; t++) {
        simulation.advanceOneTick();
      }
      fastTicks = simulation.world.tick - start;
      fastFuel = Army.fuelCapacity - army.fuel;
    }
    expect(fastTicks, lessThan(normalTicks),
        reason: 'the forced march took $fastTicks ticks against $normalTicks');
    expect(fastFuel, greaterThan(normalFuel),
        reason: 'the forced march burned $fastFuel fuel against $normalFuel');
  });

  test('TheRouteDoesNotCrossAnEnemysOtherProvinces', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final List<int> border = internalBorder(world);
    final int from = border[0];
    final int to = border[1];
    final int nation = border[2];

    final Army army = world.armiesOf(nation).first;
    army.provinceId = from;
    int cursor = from;
    int hops = 0;
    for (int guard = 0; guard < 12; guard++) {
      final int hop = MovementSystem.nextHopToward(simulation, nation, cursor, to, 4000);
      if (hop < 0) break;
      final ProvinceState step = world.provinces[hop];
      if (hop != to) {
        expect(world.nations[nation].isAtWarWith(step.controller), isFalse,
            reason: 'the route walked into ${step.nameArabic} held by a nation we are at war with');
      }
      cursor = hop;
      hops++;
      if (hop == to) break;
    }
    expect(hops, greaterThan(0), reason: 'no route was found at all');
  });
}
