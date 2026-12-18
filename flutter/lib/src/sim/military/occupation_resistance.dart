// Port of src/GrandStrategy.Sim/Military/OccupationResistance.cs.
import 'dart:math' as math;

import '../diplomacy/claims.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class OccupationResistance {
  static const int dailyRise = 2;
  static const int claimedRise = 1;
  static const int garrisonFall = 4;
  static const int revoltAt = 80;

  static void daily(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (!province.isOccupied) {
        if (province.resistance > 0) {
          province.resistance = math.max(0, province.resistance - garrisonFall);
        }
        continue;
      }
      bool garrisoned = false;
      final List<Army> here = world.armiesIn(province.id);
      for (int a = 0; a < here.length; a++) {
        if (here[a].nation != province.controller) continue;
        if (here[a].strength <= 0) continue;
        garrisoned = true;
        break;
      }
      if (garrisoned) {
        province.resistance = math.max(0, province.resistance - garrisonFall);
        continue;
      }
      final int rise = Claims.isClaimedBy(province, province.controller) ? claimedRise : dailyRise;
      province.resistance = math.min(100, province.resistance + rise);
      if (province.resistance < revoltAt) continue;

      final int occupier = province.controller;
      province.controller = province.owner;
      province.occupiedSince = -1;
      province.occupiedFrom = 255;
      province.resistance = 0;
      province.memory.add(ProvinceMemoryEntry(
          world.tick, ProvinceMemoryKind.liberated, province.owner, occupier, province.id));
      world.events.append(SimEvent(world.tick, EventType.provinceRevolted, province.owner,
          occupier, province.id, -1, 0, -1, Visibility.publicAll));
    }
  }
}
