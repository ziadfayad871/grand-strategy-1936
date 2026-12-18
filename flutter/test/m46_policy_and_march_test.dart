// M46 from the C# suite (M46_PolicyAndMarchTests.cs): the brain can choose tax
// relief and still explain the worker pressure after a reload, and signing peace
// cancels a march into the other side's ground without burning fuel. Ported case
// for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/ai/utility_brain.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/diplomacy_system.dart';
import 'package:imperium/src/sim/military/movement_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/politics/faction_system.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('AiCanChooseTaxReliefAndExplainTheWorkerPressureAfterReload', () {
    final Simulation simulation = newSimulation(41);
    final WorldState world = simulation.world;
    NationState? found;
    for (final NationState n in world.nations) {
      if (n.id == 0 || n.id == world.playerNation || n.isDefeated) continue;
      found = n;
      break;
    }
    expect(found, isNotNull);
    final NationState nation = found!;

    nation.taxRate = 65;
    nation.stability = 8;
    nation.treasury = 300;
    nation.factionMood[Faction.workers] = 4;
    nation.weights.caution = 1;
    nation.weights.aggression = 0;

    UtilityBrain.runAll(simulation);

    expect(nation.taxRate, 60);
    expect(nation.factionMood[Faction.workers], 7);

    final WorldState loaded = SaveCodec.readWorld(SaveCodec.write(world), map);
    final List<DecisionRecord> records =
        loaded.decisions.all.where((DecisionRecord r) => r.nation == nation.id).toList();
    expect(records.length, 1);
    final DecisionRecord record = records.single;
    expect(record.action, ActionType.lowerTaxes);
    // the C# asks the record for the worker-discontent points; the port keeps the
    // same numbers in the factor list, so the sum for that factor is what it means
    double points = 0;
    for (final ScoreContribution factor in record.factors) {
      if (factor.factor == ScoreFactor.workerDiscontent) points += factor.points;
    }
    expect(points, greaterThan(0));
  });

  test('SigningPeaceCancelsEntryIntoRivalTerritoryMidMarchWithoutBurningFuel', () {
    final Simulation simulation = newSimulation(42);
    final WorldState world = simulation.world;
    // any two provinces that touch and answer to different nations: that border
    // is the one the march crosses
    int from = -1, to = -1, player = 0, enemy = 0;
    for (int p = 0; p < world.provinces.length && from < 0; p++) {
      final int owner = world.provinces[p].controller;
      if (owner <= 0) continue;
      for (int k = 0; k < map.neighborCount(p); k++) {
        final int other = map.neighborAt(p, k);
        final int otherOwner = world.provinces[other].controller;
        if (otherOwner <= 0 || otherOwner == owner) continue;
        from = p;
        to = other;
        player = owner;
        enemy = otherOwner;
        break;
      }
    }
    expect(from, greaterThanOrEqualTo(0), reason: 'no two nations share a border');

    final Army army = Army()
      ..id = world.nextArmyId++
      ..nation = player
      ..provinceId = from
      ..moveTarget = -1
      ..fuel = Army.fuelCapacity;
    world.armies.add(army);
    world.nation(player)!.atWarWith.add(enemy);
    world.nation(enemy)!.atWarWith.add(player);

    expect(
        simulation
            .apply(SimCommand(CommandType.moveArmy, player, world.tick,
                provinceId: to, armyId: army.id))
            .accepted,
        isTrue);
    MovementSystem.tick(simulation);
    expect(army.isMoving, isTrue);
    expect(army.moveProgress, greaterThan(0));

    final int moodA = world.nation(player)!.factionMood[Faction.workers];
    final int moodB = world.nation(enemy)!.factionMood[Faction.workers];
    DiplomacySystem.signPeace(simulation, player, enemy);
    expect(world.nation(player)!.factionMood[Faction.workers], moodA + 8);
    expect(world.nation(enemy)!.factionMood[Faction.workers], moodB + 8);

    MovementSystem.tick(simulation);
    expect(army.isMoving, isFalse);
    expect(army.provinceId, from);
    expect(army.fuel, Army.fuelCapacity);
  });
}
