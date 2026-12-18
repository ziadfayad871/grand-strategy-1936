// Port of src/GrandStrategy.Sim/Simulation/WorldFactory.cs.
import 'dart:math' as math;
import 'dart:typed_data';

import '../core/deterministic_random.dart';
import '../map/province_map.dart';
import '../map/province_definition.dart';
import 'sim_events.dart';
import 'sim_model.dart';
import 'sim_systems/election_system.dart';
import 'simulation_config.dart';
import 'world/base_system.dart';
import 'world/general_factory.dart';
import 'world/ministry.dart';
import 'world/society.dart';
import 'world_tables.dart';

class WorldFactory {
  static WorldState create(ProvinceMap map, int seed, SimulationConfig config, int playerNation) {
    final DeterministicRandom rng = DeterministicRandom(seed == 0 ? 1 : seed);

    final WorldState world = WorldState()
      ..seed = seed
      ..tick = 0
      ..rngState = rng.state;
    world.nations = List<NationState>.generate(map.nations.length, (int i) => NationState());
    world.resizeRelations();
    for (int i = 0; i < map.nations.length; i++) {
      final NationDefinition definition = map.nations[i];
      final NationState nation = NationState()
        ..id = i & 0xFF
        ..tag = definition.tag
        ..name = definition.name
        ..nameArabic = definition.nameArabic
        ..capitalProvince = definition.capitalProvince
        ..treasury = i == 0 ? 0 : config.startingTreasury
        ..manpower = i == 0 ? 0 : config.startingManpower
        ..stability = 70
        ..warExhaustion = 0
        ..taxRate = 30
        ..goal = ScenarioGoal.none;
      if (i != 0) {
        nation.weights = NationWeights(
          0.15 + rng.nextDouble() * 0.75,
          0.15 + rng.nextDouble() * 0.75,
          0.10 + rng.nextDouble() * 0.70,
          0.05 + rng.nextDouble() * 0.70,
        );
      }
      world.nations[i] = nation;
    }

    world.provinces = List<ProvinceState>.generate(map.provinceCount, (int i) => ProvinceState());
    for (int i = 0; i < map.provinceCount; i++) {
      final ProvinceDefinition definition = map.provinces[i];
      int population = definition.population > 0
          ? definition.population
          : (definition.areaDeg2 * config.populationPerSquareDegree).round();
      if (population < config.minProvincePopulation) population = config.minProvincePopulation;
      if (population > config.maxProvincePopulation) population = config.maxProvincePopulation;
      world.provinces[i] = ProvinceState()
        ..id = i
        ..nameArabic = definition.nameArabic.isEmpty ? definition.name : definition.nameArabic
        ..name = definition.name.isEmpty ? definition.nameArabic : definition.name
        ..owner = definition.nationId
        ..controller = definition.nationId
        ..fortification = 0
        ..unrest = 0
        ..supplyLevel = 100
        ..population = population
        ..wealth = math.max(1, population ~/ 120)
        ..occupiedSince = -1
        ..occupiedFrom = 255
        ..religion = Uint8List.fromList(definition.religion);
    }

    world.alliances = Alliances.build(map);
    world.bases = BaseSystem.seed(map, world);
    world.nextBaseId = world.bases.length + 1;
    world.organizations = Organizations.build(map);
    world.recalculateStateReligions();
    Society.seed(world);
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      for (int m = 0; m < Ministries.count; m++) {
        nation.ministers[m] = Minister((25 + rng.nextUInt() % 60) & 0xFF, (35 + rng.nextUInt() % 60) & 0xFF);
      }
      if (i != playerNation) nation.autoBuild = true;
      final int capital = nation.capitalProvince;
      if (capital < 0) continue;
      world.provinces[capital].isCapital = true;
      world.provinces[capital].fortification = 3;
      final int provinceCount = world.countProvincesOf(i);
      final int strength = config.startingArmyStrength + provinceCount ~/ config.startingArmyPerProvinces;
      final Army army = Army()
        ..id = world.nextArmyId++
        ..nation = i & 0xFF
        ..provinceId = capital
        ..strength = strength
        ..morale = 80
        ..supply = 100
        ..stance = ArmyStance.defensive
        ..moveTarget = -1
        ..generalId = -1
        ..fuel = Army.fuelCapacity
        ..createdTick = 0;
      world.armies.add(army);
      nation.armyIds.add(army.id);
    }

    for (int i = 1; i < world.nations.length; i++) {
      GeneralFactory.createFor(world, world.nations[i], rng, 2);
      ElectionSystem.seed(world, world.nations[i], rng);
    }

    world.playerNation = playerNation < world.nations.length ? playerNation : 0;
    world.rngState = rng.state;
    world.events.append(SimEvent(0, EventType.simulationStarted, world.playerNation, 0, -1, -1,
        map.provinceCount, -1, Visibility.publicAll));
    return world;
  }
}
