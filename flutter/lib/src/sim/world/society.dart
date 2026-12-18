// Port of src/GrandStrategy.Sim/World/Society.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_model.dart';
import '../simulation.dart';

class Society {
  static const int maxLiteracy = 95;
  static const int minSpend = 0;
  static const int maxSpend = 30;
  static const int defaultSpend = 10;
  static const int costPerProvince = 2;
  static const int spendToGrow = 15;
  static const int spendToShrink = 5;

  static const Map<String, List<int>> _baseline = {
    'USA': [96, 70], 'CAN': [95, 70], 'GBR': [99, 72], 'FRA': [92, 66],
    'DEU': [97, 68], 'ITA': [78, 60], 'SUN': [75, 50], 'JAP': [94, 62],
    'CHI': [25, 30], 'RAJ': [13, 26], 'EGY': [18, 32], 'TUR': [20, 34],
    'IRN': [12, 28], 'IRQ': [15, 30], 'SAU': [5, 25], 'POL': [78, 58],
    'CZS': [95, 64], 'AUT': [95, 64], 'HUN': [88, 58], 'ROM': [62, 48],
    'BGR': [60, 48], 'YUG': [55, 46], 'GRC': [65, 50], 'ESP': [70, 52],
    'POR': [45, 46], 'NLD': [97, 70], 'BEL': [95, 68], 'CHE': [97, 70],
    'SWE': [99, 72], 'NOR': [99, 72], 'DNK': [99, 72], 'FIN': [98, 68],
    'IRE': [95, 62], 'MEX': [35, 36], 'BRA': [30, 34], 'ARG': [65, 50],
    'CHL': [60, 46], 'VEN': [30, 36], 'COL': [35, 36], 'PER': [25, 32],
    'ZAF': [40, 40], 'AUS': [98, 72], 'NZL': [98, 72], 'SIA': [25, 32],
    'ETH': [5, 22], 'LBR': [8, 24], 'AFG': [5, 22], 'MNG': [8, 24],
  };

  static void seed(WorldState world) {
    final List<double> wealthSum = List<double>.filled(world.nations.length, 0);
    final List<int> provinceCount = List<int>.filled(world.nations.length, 0);
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.owner >= world.nations.length) continue;
      wealthSum[province.owner] += province.wealth;
      provinceCount[province.owner]++;
    }
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      final List<int>? figures = _baseline[_tagOf(world, province.owner)];
      if (figures == null) {
        province.literacy = 30;
        province.health = 40;
        continue;
      }
      final double average = provinceCount[province.owner] == 0
          ? 0
          : wealthSum[province.owner] / provinceCount[province.owner];
      double factor = average <= 0 ? 1.0 : province.wealth / average;
      if (factor < 0.4) factor = 0.4;
      if (factor > 1.6) factor = 1.6;
      province.literacy = math.max(1, math.min(maxLiteracy, _roundHalfEven(figures[0] * (0.55 + 0.45 * factor))));
      province.health = math.max(1, math.min(maxLiteracy, _roundHalfEven(figures[1] * (0.70 + 0.30 * factor))));
    }
  }

  /// C# Math.Round(double) uses banker's rounding; Dart's round() rounds half away from zero.
  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }

  static String _tagOf(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    return state == null ? '' : state.tag;
  }

  static int literacyOf(WorldState world, int nation) {
    int sum = 0, count = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation) continue;
      sum += province.literacy;
      count++;
    }
    return count == 0 ? 0 : sum ~/ count;
  }

  static int healthOf(WorldState world, int nation) {
    int sum = 0, count = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation) continue;
      sum += province.health;
      count++;
    }
    return count == 0 ? 0 : sum ~/ count;
  }

  static int monthlyCost(WorldState world, NationState? nation) {
    if (nation == null) return 0;
    int provinces = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == nation.id) provinces++;
    }
    return (nation.educationSpend + nation.healthSpend) * provinces * costPerProvince ~/ 10;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated) continue;
      final int cost = monthlyCost(world, nation);
      bool paid = true;
      if (cost > 0) {
        if (nation.treasury >= cost) {
          nation.treasury -= cost;
        } else {
          paid = false;
        }
      }
      final int literacyStep = paid ? _step(nation.educationSpend) : -1;
      final int healthStep = paid ? _step(nation.healthSpend) : -1;
      for (int p = 0; p < world.provinces.length; p++) {
        final ProvinceState province = world.provinces[p];
        if (province.controller != nation.id) continue;
        province.literacy = math.max(0, math.min(maxLiteracy, province.literacy + literacyStep));
        province.health = math.max(0, math.min(maxLiteracy, province.health + healthStep));
      }
    }
  }

  static CommandResult setSpend(Simulation simulation, SimCommand command, NationState? actor) {
    if (actor == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    if (command.amount != 1 && command.amount != 2) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (command.textId < minSpend || command.textId > maxSpend) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (command.amount == 1) {
      actor.educationSpend = command.textId & 0xFF;
    } else {
      actor.healthSpend = command.textId & 0xFF;
    }
    return CommandResult(CommandOutcome.accepted, command);
  }

  static int _step(int spend) {
    if (spend >= spendToGrow) return 1;
    if (spend <= spendToShrink) return -1;
    return 0;
  }
}
