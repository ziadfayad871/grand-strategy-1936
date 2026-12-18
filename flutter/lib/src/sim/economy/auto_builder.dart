// Port of src/GrandStrategy.Sim/Economy/AutoBuilder.cs.
import 'dart:math' as math;

import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import 'buildings.dart';

class AutoBuilder {
  static bool _hasCivilianFactory(WorldState world, int nation) {
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation) continue;
      if (province.building == BuildingKind.civilianFactory) return true;
    }
    return false;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated || !nation.autoBuild) continue;
      final int floor = math.max(0, nation.autoBuildReserve);
      if (nation.treasury - floor < 40) continue;

      int worstProvince = -1;
      int worstKind = BuildingKind.none;
      double worstGap = 0;
      for (int p = 0; p < world.provinces.length; p++) {
        final ProvinceState province = world.provinces[p];
        if (province.controller != nation.id) continue;
        if (province.building != 0 && province.buildProgress < 100) continue;
        final double eats = province.population / simulation.config.peoplePerFoodUnit;
        final double drinks = province.population / simulation.config.peoplePerWaterUnit;
        final double foodGap = eats - province.food;
        final double waterGap = drinks - province.water;
        if (foodGap > worstGap) {
          worstGap = foodGap;
          worstProvince = p;
          worstKind = BuildingKind.farm;
        }
        if (waterGap > worstGap) {
          worstGap = waterGap;
          worstProvince = p;
          worstKind = BuildingKind.waterWorks;
        }
      }
      if (worstProvince < 0) {
        int factoryHere = -1;
        for (int p = 0; p < world.provinces.length && factoryHere < 0; p++) {
          final ProvinceState province = world.provinces[p];
          if (province.controller != nation.id) continue;
          if (province.building != 0) continue;
          if (province.food <= 0 || province.water <= 0) continue;
          factoryHere = p;
        }
        if (factoryHere >= 0 && nation.treasury - floor >= 90) {
          final BuildingSpec? factory = Buildings.of(
              _hasCivilianFactory(world, nation.id) && nation.treasury - floor >= 140
                  ? BuildingKind.militaryIndustry
                  : BuildingKind.civilianFactory);
          if (factory != null && nation.treasury - floor >= factory.cost) {
            world.provinces[factoryHere].building = factory.kind;
            world.provinces[factoryHere].buildProgress = 0;
            nation.treasury -= factory.cost;
            world.events.append(SimEvent(world.tick, EventType.buildingStarted, nation.id, 0,
                factoryHere, -1, factory.kind, -1, Visibility.forPlayer(nation.id)));
          }
        }
        continue;
      }

      final BuildingSpec? spec = Buildings.of(worstKind);
      if (spec == null || nation.treasury - floor < spec.cost) continue;
      final ProvinceState target = world.provinces[worstProvince];
      target.building = worstKind;
      target.buildProgress = 0;
      nation.treasury -= spec.cost;
      world.events.append(SimEvent(world.tick, EventType.buildingStarted, nation.id, 0,
          worstProvince, -1, worstKind, -1, Visibility.forPlayer(nation.id)));
    }
  }
}
