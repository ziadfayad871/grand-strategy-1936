// Port of src/GrandStrategy.Sim/Economy/Demography.cs.
import 'dart:math' as math;

import '../sim_model.dart';
import '../simulation.dart';
import '../world/ministry.dart';

class GrowthReason {
  static const int none = 0;
  static const int food = 1;
  static const int water = 2;
  static const int health = 3;
  static const int stability = 4;
  static const int jobs = 5;
  static const int war = 6;
  static const int emigration = 7;

  static String labelEn(int reason) {
    switch (reason) {
      case food:
        return 'food';
      case water:
        return 'water';
      case health:
        return 'health';
      case stability:
        return 'stability';
      case jobs:
        return 'jobs';
      case war:
        return 'war deaths';
      case emigration:
        return 'emigration';
      default:
        return 'steady';
    }
  }
}

class Demography {
  static const int baseGrowthPermille = 2;
  static const int maxGrowthPermille = 12;
  static const int maxLossPermille = 40;
  static const int warReason = GrowthReason.war;

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    final config = simulation.config;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.population <= 0) continue;
      final NationState? nation = world.nation(province.controller);
      if (nation == null || nation.isDefeated) continue;

      final int needsFood = math.max(1, province.population ~/ config.peoplePerFoodUnit);
      final int needsWater = math.max(1, province.population ~/ config.peoplePerWaterUnit);
      final int food = province.food >= needsFood ? 2 : -6;
      final int water = province.water >= needsWater ? 2 : -8;

      final int health = (province.health - 50) ~/ 15 -
          1 +
          _roundHalfEven(nation.stability / 25.0) +
          _roundHalfEven(Ministries.competenceMultiplier(nation.ministers[2].competence) * 2) -
          2;

      final int stability = nation.stability >= 60 ? 2 : (nation.stability >= 35 ? 0 : -4);
      final int jobs = province.goods >= math.max(1, province.population ~/ 4000)
          ? 2
          : (province.goods > 0 ? 0 : -2);

      final int war = nation.atWarWith.isNotEmpty ? -(4 + nation.warExhaustion ~/ 10) : 0;
      final int emigration = province.unrest >= 50 ? -(province.unrest ~/ 8) : 0;

      int total = baseGrowthPermille + food + water + health + stability + jobs + war + emigration;
      if (total > maxGrowthPermille) total = maxGrowthPermille;
      if (total < -maxLossPermille) total = -maxLossPermille;

      province.growthPermille = total;
      province.growthReason = _dominant(food, water, health, stability, jobs, war, emigration);

      int delta = province.population * total ~/ 1000;
      if (delta == 0 && total > 0) delta = 1;
      if (delta == 0 && total < 0) delta = -1;
      int next = province.population + delta;
      if (next < 1) next = 1;
      if (next > config.maxProvincePopulation) next = config.maxProvincePopulation;
      province.population = next;

      if (total < 0) {
        province.unrest = math.min(100, province.unrest + 1);
      } else if (total > 3) {
        province.unrest = math.max(0, province.unrest - 1);
      }
    }
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }

  static int _dominant(int food, int water, int health, int stability, int jobs, int war, int emigration) {
    int worst = 0;
    int reason = GrowthReason.none;
    if (food < worst) {
      worst = food;
      reason = GrowthReason.food;
    }
    if (water < worst) {
      worst = water;
      reason = GrowthReason.water;
    }
    if (health < worst) {
      worst = health;
      reason = GrowthReason.health;
    }
    if (stability < worst) {
      worst = stability;
      reason = GrowthReason.stability;
    }
    if (jobs < worst) {
      worst = jobs;
      reason = GrowthReason.jobs;
    }
    if (war < worst) {
      worst = war;
      reason = GrowthReason.war;
    }
    if (emigration < worst) {
      worst = emigration;
      reason = GrowthReason.emigration;
    }
    if (reason == GrowthReason.none) {
      int best = 0;
      if (food > best) {
        best = food;
        reason = GrowthReason.food;
      }
      if (water > best) {
        best = water;
        reason = GrowthReason.water;
      }
      if (health > best) {
        best = health;
        reason = GrowthReason.health;
      }
      if (stability > best) {
        best = stability;
        reason = GrowthReason.stability;
      }
      if (jobs > best) {
        best = jobs;
        reason = GrowthReason.jobs;
      }
    }
    return reason;
  }
}
