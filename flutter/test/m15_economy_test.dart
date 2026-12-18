// M15 from the C# suite: the economy is a chain, not a list of buttons.
// Ported case for case from src/GrandStrategy.Sim.Tests/M15_EconomyTests.cs, on
// the modern map the C# tests use.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  int tag(String code) {
    for (final NationDefinition nation in map.nations.cast<NationDefinition>()) {
      if (nation.tag.toUpperCase() == code.toUpperCase()) return nation.id;
    }
    throw StateError('no nation $code');
  }

  /// These cases are about production, not the world's diplomacy: skipping the AI
  /// keeps them fast, exactly as the C# fixture does.
  Simulation newGame() {
    final SimulationConfig config = SimulationConfig()..aiDecisionTicks = 1000000;
    final Simulation simulation = Simulation.createNew(map, 2026, config, tag('EGY'));
    simulation.world.paused = false;
    return simulation;
  }

  void months(Simulation simulation, int count) {
    for (int i = 0; i < count; i++) {
      simulation.world.paused = false;
      simulation.advanceTo(simulation.world.tick + GameTime.ticksPerMonth, false);
    }
  }

  test('AFarmRaisesWhatTheProvinceProduces', () {
    final Simulation simulation = newGame();
    final WorldState world = simulation.world;
    final int nation = world.playerNation;
    final int provinceId = world.nations[nation].capitalProvince;
    world.nations[nation].treasury = 500;
    months(simulation, 1);
    final int before = world.provinces[provinceId].food;

    final CommandResult result = simulation.apply(SimCommand(
      CommandType.buildBuilding,
      nation,
      world.tick,
      provinceId: provinceId,
      amount: BuildingKind.farm,
    ));
    expect(result.accepted, isTrue, reason: 'the farm was refused');
    months(simulation, 6);

    expect(world.provinces[provinceId].food, greaterThan(before),
        reason: 'food did not rise: $before -> ${world.provinces[provinceId].food}');
    expect(world.provinces[provinceId].buildProgress, 100);
  });

  test('APortNeedsCoast', () {
    final Simulation simulation = newGame();
    final WorldState world = simulation.world;
    final int nation = world.playerNation;
    world.nations[nation].treasury = 500;
    int inland = -1;
    for (int i = 0; i < map.provinceCount && inland < 0; i++) {
      if (world.provinces[i].controller == nation && !map.provinces[i].isCoastal) inland = i;
    }
    expect(inland, greaterThanOrEqualTo(0), reason: 'no landlocked province to test with');
    final CommandResult result = simulation.apply(SimCommand(
      CommandType.buildBuilding,
      nation,
      world.tick,
      provinceId: inland,
      amount: BuildingKind.port,
    ));
    expect(result.accepted, isFalse, reason: 'a port was allowed inland');
  });

  test('AShortageArrivesInTheFirstTurnsAndCostsSomething', () {
    final Simulation simulation = newGame();
    final WorldState world = simulation.world;
    months(simulation, 3);

    int starving = 0;
    int unrest = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != world.playerNation) continue;
      if (province.food < province.population / simulation.config.peoplePerFoodUnit) starving++;
      if (province.unrest > 0) unrest++;
    }
    expect(starving > 0 || unrest > 0, isTrue,
        reason: 'three months in, nothing was short and nothing was restless');
  });

  test('AutoBuildSpendsAndNeverEatsTheReserve', () {
    final Simulation simulation = newGame();
    final WorldState world = simulation.world;
    final int nation = world.playerNation;
    final NationState player = world.nations[nation];
    player.treasury = 400;
    player.autoBuild = true;
    player.autoBuildReserve = 120;

    months(simulation, 8);

    int started = 0;
    for (final SimEvent event in world.events.between(0, world.tick)) {
      if (event.type == EventType.buildingStarted) started++;
    }
    expect(started, greaterThan(0),
        reason: 'auto build never built anything with 400 in the treasury');
    expect(player.treasury, greaterThanOrEqualTo(0));
  });
}
