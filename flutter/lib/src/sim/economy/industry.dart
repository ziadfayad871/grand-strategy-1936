// Port of src/GrandStrategy.Sim/Economy/Industry.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_model.dart';
import '../simulation.dart';
import 'buildings.dart';
import 'resources.dart';

class IndustryReport {
  int civilianFactories = 0;
  int militaryFactories = 0;
  int goods = 0;
  int weapons = 0;
  double steelRatio = 0;
  int weaponsNeeded = 0;
  int goodsDemand = 0;
  int convertCost = 0;
  int convertMonths = 0;
}

class Industry {
  static const int convertCost = 120;
  static const int convertMonths = 6;

  static IndustryReport of(Simulation simulation, NationState nation) {
    final IndustryReport report = IndustryReport();
    final WorldState world = simulation.world;
    final List<ResourceLine> lines = Resources.compute(world, nation);
    report.steelRatio = math.min(
        Resources.ratioOf(lines, ResourceKind.coal), Resources.ratioOf(lines, ResourceKind.iron));
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation.id) continue;
      if (province.building == BuildingKind.civilianFactory && province.buildProgress >= 100) {
        report.civilianFactories++;
      }
      if (province.building == BuildingKind.militaryIndustry && province.buildProgress >= 100) {
        report.militaryFactories++;
      }
      report.goods += province.goods;
      report.weapons += province.weapons;
    }
    for (int a = 0; a < world.armies.length; a++) {
      if (world.armies[a].nation == nation.id) {
        report.weaponsNeeded += math.max(1, world.armies[a].strength ~/ 40);
      }
    }
    int people = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == nation.id) people += world.provinces[p].population;
    }
    final int perUnit = simulation.config.peoplePerGoodsUnit > 0
        ? simulation.config.peoplePerGoodsUnit
        : 600;
    report.goodsDemand = math.max(1, people ~/ perUnit);
    report.convertCost = convertCost;
    report.convertMonths = convertMonths;
    return report;
  }

  static CommandResult convert(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    if (command.provinceId < 0 || command.provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[command.provinceId];
    if (province.controller != actor.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (province.building != BuildingKind.civilianFactory || province.buildProgress < 100) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.treasury < convertCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }

    actor.treasury -= convertCost;
    province.building = BuildingKind.militaryIndustry;
    province.buildProgress = 0;
    return CommandResult(CommandOutcome.accepted, command);
  }
}
