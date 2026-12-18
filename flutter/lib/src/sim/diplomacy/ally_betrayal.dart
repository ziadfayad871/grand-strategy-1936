// Port of src/GrandStrategy.Sim/Diplomacy/AllyBetrayal.cs.
import 'dart:math' as math;

import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class AllyBetrayal {
  static const int riskToLeave = 70;
  static const double leaveChance = 0.25;

  static int strength(WorldState world, int nation) {
    int strength = 0;
    for (int i = 0; i < world.armies.length; i++) {
      if (world.armies[i].nation == nation) strength += world.armies[i].strength;
    }
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == nation) strength += 10;
    }
    return strength;
  }

  static int risk(WorldState world, int member, int partner) {
    final NationState? self = world.nation(member);
    final NationState? other = world.nation(partner);
    if (self == null || other == null || self.id == other.id) return 0;
    final int mine = strength(world, member);
    final int theirs = math.max(1, strength(world, partner));
    int risk = 0;
    if (mine >= theirs * 2) risk += 25;
    if (mine >= theirs * 3) risk += 20;
    risk += other.warExhaustion ~/ 2;
    risk += other.grievances[member] ~/ 4;
    if (other.isAlliedWith(member)) risk -= 10;
    if (risk < 0) risk = 0;
    if (risk > 100) risk = 100;
    return risk;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int a = 0; a < world.alliances.length; a++) {
      final Alliance alliance = world.alliances[a];
      if (alliance.members.length < 2) continue;
      for (int m = alliance.members.length - 1; m >= 0; m--) {
        final int member = alliance.members[m];
        final NationState? self = world.nation(member);
        if (self == null || self.isDefeated) continue;
        int weakest = 0;
        int worst = 0;
        for (int o = 0; o < alliance.members.length; o++) {
          final int partner = alliance.members[o];
          if (partner == member) continue;
          final int r = risk(world, member, partner);
          if (r <= worst) continue;
          worst = r;
          weakest = partner;
        }
        if (weakest == 0 || worst < riskToLeave) continue;
        if (simulation.rng.nextDouble() >= leaveChance) continue;

        alliance.members.remove(member);
        self.allies.remove(weakest);
        final NationState? left = world.nation(weakest);
        if (left != null) left.allies.remove(member);
        self.reputationLoss();
        if (left != null) {
          left.grievances[member] = math.min(255, left.grievances[member] + 40);
        }
        world.events.append(SimEvent(world.tick, EventType.allianceBroken, member, weakest, -1, -1,
            worst, -1, Visibility.publicAll));
        break;
      }
    }
  }
}
