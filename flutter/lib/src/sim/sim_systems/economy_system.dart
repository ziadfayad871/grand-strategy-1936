// Port of src/GrandStrategy.Sim/Simulation/EconomySystem.cs.
import 'dart:math' as math;

import '../diplomacy/coalitions.dart';
import '../economy/auto_builder.dart';
import '../economy/central_bank.dart';
import '../economy/chokepoints.dart';
import '../economy/debt.dart';
import '../economy/demography.dart';
import '../economy/production_system.dart';
import '../economy/trade_system.dart';
import '../military/navy.dart';
import '../science/research.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/difficulty.dart';
import '../world/government.dart';
import '../world/ministry.dart';
import '../world/subject.dart';
import '../world/organization_system.dart';
import 'goal_system.dart';
import 'religion_system.dart';

class EconomySystem {
  static (double, double, int) projected(Simulation simulation, int nationId) {
    final WorldState world = simulation.world;
    final config = simulation.config;
    double income = 0;
    double upkeep = 0;
    int manpower = 0;
    if (nationId <= 0 || nationId >= world.nations.length) return (income, upkeep, manpower);
    final NationState nation = world.nations[nationId];
    int population = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation.id) continue;
      income += province.wealth *
          (nation.taxRate / 100.0) *
          config.taxIncomePerWealth *
          Governments.taxMultiplier(nation.government) *
          Ministries.competenceMultiplier(nation.ministers[0].competence);
      population += province.population;
    }
    income *= Difficulty.incomeMultiplier(world, nationId);
    for (int a = 0; a < world.armies.length; a++) {
      if (world.armies[a].nation == nation.id) {
        upkeep += world.armies[a].strength * config.armyUpkeepPerThousand;
      }
    }
    manpower = math.max(
        1, (population ~/ 4000 * Difficulty.manpowerMultiplier(world, nationId)).toInt());
    return (income, upkeep, manpower);
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    final config = simulation.config;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated) continue;
      nation.tradeIncome = 0;

      double income = 0;
      int population = 0;
      for (int p = 0; p < world.provinces.length; p++) {
        final ProvinceState province = world.provinces[p];
        if (province.controller != nation.id) continue;
        income += province.wealth *
            (nation.taxRate / 100.0) *
            config.taxIncomePerWealth *
            Governments.taxMultiplier(nation.government) *
            Ministries.competenceMultiplier(nation.ministers[0].competence) *
            (1.0 - province.unrest / 200.0);
        population += province.population;
      }

      income *= OrganizationSystem.incomeMultiplier(world, nation.id);
      income *= NavySystem.blockadeMultiplier(world, nation.id);
      income *= ResearchSystem.incomeMultiplier(world, nation.id);
      income *= TradeSystem.incomeMultiplier(world, nation.id);
      income *= CentralBank.incomeMultiplier(world, nation.id);
      income *= Difficulty.incomeMultiplier(world, nation.id);

      double upkeep = 0;
      for (int a = 0; a < world.armies.length; a++) {
        if (world.armies[a].nation == nation.id) {
          upkeep += world.armies[a].strength * config.armyUpkeepPerThousand;
        }
      }

      double tribute = 0;
      if (nation.overlord != Subjects.noOverlord) {
        final NationState? overlord = world.nation(nation.overlord);
        if (overlord != null && !overlord.isDefeated && income > 0) {
          tribute = income * Subjects.tributeShare(nation.subject);
          overlord.treasury += _roundHalfEven(tribute);
          if (overlord.treasury > config.maxTreasury) overlord.treasury = config.maxTreasury;
        }
      }
      nation.treasury += _roundHalfEven(income - upkeep - tribute);
      if (nation.treasury < 0) {
        nation.treasury = 0;
        nation.stability = math.max(0, nation.stability - 2);
      }
      if (nation.treasury > config.maxTreasury) nation.treasury = config.maxTreasury;

      nation.manpower += math.max(
          1,
          (population ~/ 4000 *
                  Ministries.competenceMultiplier(nation.ministers[1].competence) *
                  Difficulty.manpowerMultiplier(world, nation.id))
              .toInt());
      if (nation.warExhaustion > 0 && nation.atWarWith.isEmpty) nation.warExhaustion--;
    }

    OrganizationSystem.monthly(simulation);
    DebtSystem.monthly(simulation);
    Demography.monthly(simulation);
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated) continue;
      final int drift = OrganizationSystem.stabilityDrift(world, nation.id);
      if (drift != 0) {
        nation.stability = math.max(0, math.min(100, nation.stability + drift));
      }
    }
    ReligionSystem.monthly(simulation);
    ProductionSystem.monthly(simulation);
    Chokepoints.monthly(simulation);
    AutoBuilder.monthly(simulation);
    Coalitions.monthly(simulation);
    GoalSystem.monthly(simulation);
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
