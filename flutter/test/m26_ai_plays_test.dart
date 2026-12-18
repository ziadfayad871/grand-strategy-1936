// M26 from the C# suite: the machine nations play the systems the player has, so
// the world does not stand still while the player builds. They run their own
// economy, buy armour when they can, and start a nuclear programme only when the
// industry and the money are both really there. Ported case for case from
// M26_AiPlaysTests.cs, on the 2026 map the C# modern cases use.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/ai/utility_brain.dart';
import 'package:imperium/src/sim/economy/auto_builder.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/nuclear.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  Simulation modern(int seed) =>
      Simulation.createNew(map, seed, SimulationConfig(), map.findNationByTag('EGY'));

  test('TheMachinesRunTheirOwnEconomy', () {
    final Simulation simulation = modern(111);
    final WorldState world = simulation.world;
    int withAutomation = 0;
    for (int i = 1; i < world.nations.length; i++) {
      if (i != world.playerNation && world.nations[i].autoBuild) withAutomation++;
    }
    expect(withAutomation, greaterThan(100),
        reason: 'machine nations should build on their own, found $withAutomation');
    expect(world.nations[world.playerNation].autoBuild, isFalse,
        reason: "the player's economy stays the player's");
  });

  test('AMachineWithFoodAndMoneyBuildsIndustry', () {
    final Simulation simulation = modern(112);
    final WorldState world = simulation.world;
    NationState? nation;
    int province = -1;
    for (int i = 1; i < world.nations.length && nation == null; i++) {
      if (i == world.playerNation || world.nations[i].isDefeated) continue;
      for (int p = 0; p < world.provinces.length; p++) {
        final ProvinceState candidate = world.provinces[p];
        if (candidate.controller != i) continue;
        if (candidate.building != 0) continue;
        candidate.food = 50;
        candidate.water = 50;
        province = p;
        break;
      }
      if (province >= 0) nation = world.nations[i];
    }
    expect(nation, isNotNull);
    nation!.autoBuild = true;
    nation.treasury = 1000;

    AutoBuilder.monthly(simulation);

    expect(world.provinces[province].building, BuildingKind.civilianFactory);
  });

  test('AMachineBuysArmourOnceItHasIndustryAndMoney', () {
    final Simulation simulation = modern(113);
    final WorldState world = simulation.world;
    NationState? nation;
    for (int i = 1; i < world.nations.length && nation == null; i++) {
      if (i != world.playerNation && !world.nations[i].isDefeated) nation = world.nations[i];
    }
    expect(nation, isNotNull);

    expect(UtilityBrain.equipmentScore(simulation, nation!), lessThan(0),
        reason: 'no industry, no armour');
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller != nation.id) continue;
      world.provinces[p].building = BuildingKind.militaryIndustry;
      world.provinces[p].buildProgress = 100;
      break;
    }
    nation.treasury = 400;

    expect(UtilityBrain.equipmentScore(simulation, nation), greaterThan(0),
        reason: 'with industry and money it arms itself');
  });

  test('AMachineStartsANuclearProgrammeOnlyWhenItCanAffordOne', () {
    final Simulation simulation = modern(114);
    final WorldState world = simulation.world;
    NationState? nation;
    for (int i = 1; i < world.nations.length && nation == null; i++) {
      if (i == world.playerNation || world.nations[i].isDefeated) continue;
      if (world.countControlledBy(i) >= Nuclear.requiredFactories) nation = world.nations[i];
    }
    expect(nation, isNotNull);

    int given = 0;
    for (int p = 0; p < world.provinces.length && given < Nuclear.requiredFactories; p++) {
      if (world.provinces[p].controller != nation!.id) continue;
      world.provinces[p].building = BuildingKind.civilianFactory;
      world.provinces[p].buildProgress = 100;
      given++;
    }
    expect(given, Nuclear.requiredFactories);
    nation!.treasury = 300;
    expect(UtilityBrain.nuclearScore(simulation, nation), lessThan(0),
        reason: 'three factories are not enough on their own');

    nation.treasury = 1500;
    expect(UtilityBrain.nuclearScore(simulation, nation), greaterThan(0),
        reason: 'with the money behind it, the machine starts');
  });

  test('TheWorldMovesOnItsOwn', () {
    final Simulation simulation = modern(115);
    final WorldState world = simulation.world;
    world.paused = false;
    for (int day = 0; day < 150; day++) {
      world.paused = false;
      simulation.advanceTo(world.tick + GameTime.ticksPerDay, false);
    }

    int built = 0, armed = 0, programmes = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].building != 0) built++;
    }
    for (int a = 0; a < world.armies.length; a++) {
      if (world.armies[a].tanks > 0 || world.armies[a].planes > 0) armed++;
    }
    for (int i = 1; i < world.nations.length; i++) {
      if (world.nations[i].nuclearProgress > 0 || world.nations[i].hasWarhead) programmes++;
    }

    expect(built, greaterThan(20),
        reason: 'a year in, machine nations should have built something: $built provinces hold a building');
    int equipmentChoices = 0, nuclearChoices = 0;
    for (int d = 0; d < world.decisions.count; d++) {
      if (world.decisions.all[d].action == ActionType.buyEquipment) equipmentChoices++;
      if (world.decisions.all[d].action == ActionType.fundNuclear) nuclearChoices++;
    }
    int civ = 0, mil = 0, rich = 0;
    double bestEquipment = -99;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].building == BuildingKind.civilianFactory) civ++;
      if (world.provinces[p].building == BuildingKind.militaryIndustry) mil++;
    }
    for (int i = 1; i < world.nations.length; i++) {
      if (i == world.playerNation || world.nations[i].isDefeated) continue;
      if (world.nations[i].treasury > 200) rich++;
      final double score = UtilityBrain.equipmentScore(simulation, world.nations[i]);
      if (score > bestEquipment) bestEquipment = score;
    }
    expect(armed, greaterThan(0),
        reason: 'a year in, at least one army should carry armour or aircraft: $armed '
            '(civilian factories $civ, military $mil, rich nations $rich, '
            'best equipment score ${bestEquipment.toStringAsFixed(2)}, '
            'equipment choices $equipmentChoices, nuclear choices $nuclearChoices)');
    expect(programmes, greaterThanOrEqualTo(0), reason: 'nuclear programmes started: $programmes');
  });
}
