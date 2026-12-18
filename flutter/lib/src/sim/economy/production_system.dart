// Port of src/GrandStrategy.Sim/Economy/ProductionSystem.cs.
import 'dart:math' as math;

import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../simulation_config.dart';
import 'buildings.dart';
import 'resources.dart';

class ProductionSystem {
  static const double damOwnBonus = 1.6;
  static const double damNeighbourCost = 0.92;

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    final SimulationConfig config = simulation.config;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated) continue;
      nation.food = 0;
      nation.water = 0;
      nation.goods = 0;
      nation.weapons = 0;
    }

    final List<List<ResourceLine>?> resourceLines =
        List<List<ResourceLine>?>.filled(world.nations.length, null);
    for (int i = 1; i < world.nations.length; i++) {
      resourceLines[i] = Resources.compute(world, world.nations[i]);
    }

    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller == 0) continue;
      final NationState? nation = world.nation(province.controller);
      if (nation == null || nation.isDefeated) continue;

      _advanceConstruction(simulation, province);

      final BuildingSpec? spec = Buildings.of(province.building);
      final double eatsRations =
          math.max(1.0, province.population / config.peoplePerFoodUnit.toDouble());
      final double drinksRations =
          math.max(1.0, province.population / config.peoplePerWaterUnit.toDouble());
      double food = eatsRations * config.foodSelfSufficiency;
      double water = waterOutput(simulation, province);
      double weapons = math.max(1.0, province.population / config.peoplePerWeaponsUnit.toDouble());
      double trade = 0, tax = 0;
      if (spec != null) {
        food *= 1.0 + spec.food;
        water *= 1.0 + spec.water;
        weapons *= 1.0 + spec.weapons;
        trade += spec.trade;
        tax += spec.tax;
      }

      final List<ResourceLine> lines = resourceLines[nation.id]!;
      weapons *= Resources.weaponsMultiplier(lines);


      final int madeFood = food.ceil();
      final int madeWater = water.ceil();
      final int madeGoods = goodsOutput(config, province, spec, lines);
      final int madeWeapons = weapons.ceil();

      final int eats = eatsRations.ceil();
      final int drinks = drinksRations.ceil();

      province.food = madeFood;
      province.water = madeWater;
      province.goods = madeGoods;
      province.weapons = madeWeapons;

      final int foodGap = eats - madeFood;
      final int waterGap = drinks - madeWater;
      if (foodGap > 0 || waterGap > 0) {
        final int loss = math.max(
            1,
            province.population ~/
                200 *
                ((foodGap > 0 ? 1 : 0) + (waterGap > 0 ? 1 : 0)));
        province.population = math.max(1, province.population - loss);
        final int crowding = province.wealth > 0
            ? math.min(4, province.population ~/ math.max(1, province.wealth) ~/ 25)
            : 0;
        final int extra = (100 - province.supplyLevel) ~/ 18;
        final int severity = config.shortageUnrest + (extra > 0 ? extra : 0) + crowding;
        province.unrest = math.min(100, province.unrest + severity);
        if (world.tick % 12 == 0) {
          world.events.append(SimEvent(world.tick, EventType.provinceStarving,
              province.controller, 0, province.id, -1, loss, -1, Visibility.publicAll));
        }
      } else {
        province.unrest = math.max(0, province.unrest - 1);
      }

      nation.food += math.max(0, madeFood - eats);
      nation.water += math.max(0, madeWater - drinks);
      nation.goods += madeGoods;
      nation.weapons += madeWeapons;

      nation.treasury += goodsRevenue(config, madeGoods, trade);
      if (tax > 0) nation.treasury += _roundHalfEven(province.wealth * tax);
    }

    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated) continue;
      int need = 0;
      for (int a = 0; a < world.armies.length; a++) {
        if (world.armies[a].nation == nation.id) {
          need += math.max(1, world.armies[a].strength ~/ 40);
        }
      }
      if (need <= 0) continue;
      if (nation.weapons >= need) {
        nation.weapons -= need;
        continue;
      }
      for (int a = 0; a < world.armies.length; a++) {
        final Army army = world.armies[a];
        if (army.nation != nation.id) continue;
        army.strength = math.max(1, army.strength - math.max(1, army.strength ~/ 50));
      }
      nation.weapons = 0;
    }
  }

  /// Monthly goods at today's wealth, building and access to coal. The card
  /// uses the same calculation as the monthly production step.
  static int goodsOutput(SimulationConfig config, ProvinceState province,
      BuildingSpec? building, List<ResourceLine> lines) {
    double goods = math.max(1.0, province.wealth * config.goodsPerWealth);
    if (building != null) goods *= 1.0 + building.goods;
    goods *= Resources.goodsMultiplier(lines);
    return goods.ceil();
  }

  static int goodsRevenue(SimulationConfig config, int goods, double trade) =>
      _roundHalfEven(goods * config.goodsValuePerUnit * (1.0 + trade));

  static double waterOutput(Simulation simulation, ProvinceState province) {
    final SimulationConfig config = simulation.config;
    final double drinks =
        math.max(1.0, province.population / config.peoplePerWaterUnit.toDouble());
    double water = drinks * config.waterSelfSufficiency;
    final BuildingSpec? spec = Buildings.of(province.building);
    if (spec != null) water *= 1.0 + spec.water;
    if (province.building == BuildingKind.dam && province.buildProgress >= 100) {
      water *= damOwnBonus;
    } else if (hasFinishedDamNextDoor(simulation, province)) {
      water *= damNeighbourCost;
    }
    return water;
  }

  static bool hasFinishedDamNextDoor(Simulation simulation, ProvinceState province) {
    final List<int> neighbours = simulation.map.neighbors(province.id);
    for (int i = 0; i < neighbours.length; i++) {
      final ProvinceState next = simulation.world.provinces[neighbours[i]];
      if (next.building != BuildingKind.dam) continue;
      if (next.buildProgress >= 100) return true;
    }
    return false;
  }

  static void _advanceConstruction(Simulation simulation, ProvinceState province) {
    if (province.building == 0) return;
    if (province.buildProgress >= 100) return;
    final BuildingSpec? spec = Buildings.of(province.building);
    final int months = spec == null ? 4 : math.max(1, spec.months);
    final int step = math.max(1, (100.0 / months).ceil());
    province.buildProgress = math.min(100, province.buildProgress + step);
    if (province.buildProgress >= 100) {
      if (spec != null && spec.defense > 0) {
        province.fortification = math.min(10, province.fortification + spec.defense);
      }
      simulation.world.events.append(SimEvent(simulation.world.tick,
          EventType.buildingCompleted, province.controller, 0, province.id, -1,
          province.building, -1, Visibility.publicAll));
    }
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
