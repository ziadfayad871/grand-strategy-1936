// Port of src/GrandStrategy.Sim/Diplomacy/Coalitions.cs.
import 'dart:math' as math;

import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class Coalitions {
  static const int coalitionThresholdProvinces = 60;
  static const int targetCooldownTicks = 24 * 30 * 24;
  static const int worldCooldownTicks = 24 * 30 * 6;

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    int living = 0;
    for (int i = 1; i < world.nations.length; i++) {
      if (!world.nations[i].isDefeated) living++;
    }
    if (living < 3) return;

    final int average = world.provinces.length ~/ math.max(1, living);
    for (int i = 1; i < world.nations.length; i++) {
      final NationState giant = world.nations[i];
      if (giant.isDefeated) continue;
      final int controlled = world.countControlledBy(giant.id);
      if (controlled < coalitionThresholdProvinces) continue;
      if (controlled < average * 3) continue;
      if (_hasRecentCoalition(world, giant.id)) continue;
      if (_hasAnyRecentCoalition(world)) continue;
      if (!_isThreatening(giant)) continue;

      int members = 0;
      for (int j = 1; j < world.nations.length; j++) {
        if (j == giant.id) continue;
        final NationState other = world.nations[j];
        if (other.isDefeated) continue;
        final bool hostile = other.grievances[giant.id] >= 60 ||
            giant.isAtWarWith(other.id) ||
            _borders(simulation, giant.id, other.id);
        if (!hostile) continue;
        if (!other.allies.contains(giant.id) && other.id != giant.id && !other.isAtWarWith(giant.id)) {
          if (!other.atWarWith.contains(giant.id)) other.atWarWith.add(giant.id);
          if (!giant.atWarWith.contains(other.id)) giant.atWarWith.add(other.id);
        }
        members++;
      }
      if (members < 3) continue;
      world.events.append(SimEvent(world.tick, EventType.coalitionFormed, 0, giant.id, -1, -1,
          members, -1, Visibility.publicAll));
    }
  }

  static bool _hasRecentCoalition(WorldState world, int target) {
    for (int i = world.events.count - 1; i >= 0; i--) {
      final SimEvent evt = world.events[i];
      if (evt.type != EventType.coalitionFormed) continue;
      if (evt.target != target) continue;
      return world.tick - evt.tick < targetCooldownTicks;
    }
    return false;
  }

  static bool _hasAnyRecentCoalition(WorldState world) {
    for (int i = world.events.count - 1; i >= 0; i--) {
      final SimEvent evt = world.events[i];
      if (evt.type != EventType.coalitionFormed) continue;
      return world.tick - evt.tick < worldCooldownTicks;
    }
    return false;
  }

  static bool _isThreatening(NationState nation) {
    return nation.provincesTaken > 0 || nation.atWarWith.isNotEmpty || nation.warsDeclared >= 3;
  }

  static bool _borders(Simulation simulation, int a, int b) {
    final WorldState world = simulation.world;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller != a) continue;
      final List<int> neighbours = simulation.map.neighbors(p);
      for (int k = 0; k < neighbours.length; k++) {
        if (world.provinces[neighbours[k]].controller == b) return true;
      }
    }
    return false;
  }
}
