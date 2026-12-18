// Port of src/GrandStrategy.Sim/Narrative/PeopleMemory.cs.
import 'dart:math' as math;

import '../sim_model.dart';
import '../simulation.dart';

class MemoryLine {
  String text = '';
  String provinceName = '';
  String provinceNameArabic = '';
  int tick = 0;
}

class PeopleMemoryReport {
  final List<MemoryLine> recent = [];
  final List<MapEntry<NationState, int>> grievances = [];
  int occupiedProvinces = 0;
  int unrestFromMemory = 0;
}

class PeopleMemory {
  static const int monthsOfLivingMemory = 12;
  static const int unrestPerRememberedOccupation = 2;
  static const int unrestFloor = 25;

  static PeopleMemoryReport of(Simulation simulation, NationState nation) {
    final PeopleMemoryReport report = PeopleMemoryReport();
    final WorldState world = simulation.world;
    final int window = monthsOfLivingMemory * simulation.config.economyTicks;
    final List<MapEntry<int, MemoryLine>> recent = [];
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.owner != nation.id && province.controller != nation.id) continue;
      if (province.isOccupied) report.occupiedProvinces++;
      if (province.isOccupied && world.tick - province.occupiedSince <= window) {
        report.unrestFromMemory += unrestPerRememberedOccupation;
      }
      for (int m = 0; m < province.memory.length; m++) {
        final ProvinceMemoryEntry entry = province.memory[m];
        if (world.tick - entry.tick > window) continue;
        final bool ours = entry.actor == nation.id || entry.victim == nation.id;
        if (!ours && province.owner != nation.id && province.controller != nation.id) continue;
        final NationState? actor = world.nation(entry.actor);
        final NationState? victim = world.nation(entry.victim);
        final MemoryLine line = MemoryLine()
          ..text = _describe(entry, actor, victim)
          ..provinceName = province.name
          ..provinceNameArabic = province.nameArabic
          ..tick = entry.tick;
        recent.add(MapEntry<int, MemoryLine>(entry.tick, line));
      }
    }
    recent.sort((MapEntry<int, MemoryLine> a, MapEntry<int, MemoryLine> b) =>
        b.key.compareTo(a.key));
    for (int i = 0; i < recent.length && i < 3; i++) {
      report.recent.add(recent[i].value);
    }

    for (int n = 1; n < world.nations.length; n++) {
      final NationState other = world.nations[n];
      if (other.id == nation.id) continue;
      final int grievance = nation.grievances[other.id];
      if (grievance <= 0) continue;
      report.grievances.add(MapEntry<NationState, int>(other, grievance));
    }
    report.grievances.sort((MapEntry<NationState, int> a, MapEntry<NationState, int> b) {
      final int byValue = b.value.compareTo(a.value);
      return byValue != 0 ? byValue : a.key.id.compareTo(b.key.id);
    });
    return report;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    final int window = monthsOfLivingMemory * simulation.config.economyTicks;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller == 0) continue;
      if (world.tick - province.occupiedSince > window) continue;
      if (!province.isOccupied && province.occupiedSince < 0) continue;
      if (province.unrest >= unrestFloor) continue;
      province.unrest = math.min(unrestFloor, province.unrest + unrestPerRememberedOccupation);
    }
  }

  static String _describe(ProvinceMemoryEntry entry, NationState? actor, NationState? victim) {
    final String actorName = actor != null ? actor.nameArabic : '';
    switch (entry.kind) {
      case ProvinceMemoryKind.occupied:
        return 'احتلها $actorName';
      case ProvinceMemoryKind.liberated:
        return 'اتحررت من $actorName';
      case ProvinceMemoryKind.battle:
        return 'معركة';
      case ProvinceMemoryKind.massacred:
        return 'مذبحة';
      case ProvinceMemoryKind.starved:
        return 'مجاعة';
      case ProvinceMemoryKind.fortified:
        return 'تحصينات جديدة';
      case ProvinceMemoryKind.capitalHeld:
        return 'العاصمة وقعت في إيد $actorName';
      default:
        return 'حدث';
    }
  }
}
