// Port of src/GrandStrategy.Sim/Economy/Customs.cs.
import 'dart:math' as math;

import '../../map/province_map.dart';
import '../commands.dart';
import '../sim_model.dart';
import '../simulation.dart';
import 'buildings.dart';

class Customs {
  static const int defaultTariff = 15;
  static const int maxTariff = 40;
  static const int smugglingThreshold = 25;
  static const double revenuePerWealth = 0.02;

  static int ports(WorldState world, int nation, ProvinceMap? map) {
    int ports = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != nation) continue;
      if (province.building != BuildingKind.port) continue;
      if (map != null && i < map.provinces.length && !map.provinces[i].isCoastal) continue;
      ports++;
    }
    return ports;
  }

  static double revenue(WorldState world, NationState? nation, ProvinceMap? map) {
    if (nation == null || map == null) return 0;
    double revenue = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != nation.id) continue;
      if (province.building != BuildingKind.port) continue;
      if (i < map.provinces.length && !map.provinces[i].isCoastal) continue;
      revenue += province.wealth * revenuePerWealth * (nation.tariffRate / 10.0);
    }
    return revenue;
  }

  static void monthly(WorldState world, ProvinceMap? map) {
    if (map == null) return;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated || nation.tariffRate <= smugglingThreshold) continue;
      final int over = nation.tariffRate - smugglingThreshold;
      for (int i = 0; i < world.provinces.length; i++) {
        final ProvinceState province = world.provinces[i];
        if (province.controller != nation.id) continue;
        if (province.building != BuildingKind.port) continue;
        if (i < map.provinces.length && !map.provinces[i].isCoastal) continue;
        province.unrest = math.min(100, province.unrest + over ~/ 5);
      }
    }
  }

  static CommandResult setTariff(Simulation simulation, SimCommand command, NationState? actor) {
    if (actor == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    if (command.amount < 0 || command.amount > maxTariff) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    actor.tariffRate = command.amount & 0xFF;
    return CommandResult(CommandOutcome.accepted, command);
  }
}
