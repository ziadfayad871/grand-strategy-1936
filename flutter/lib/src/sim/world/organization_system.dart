// Port of src/GrandStrategy.Sim/World/OrganizationSystem.cs.
import 'dart:math' as math;

import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world_tables.dart';

class OrganizationSystem {
  static const int sanctionReputationFloor = 40;
  static const int sanctionWarMonths = 3;
  static const double sanctionIncomeFactor = 0.75;
  static const int sanctionStabilityDrain = 2;

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 0; i < world.organizations.length; i++) {
      final Organization organization = world.organizations[i];
      organization.sanctioned.clear();
      organization.suspended.clear();

      if (organization.canSanction) {
        for (int n = 1; n < world.nations.length; n++) {
          final NationState nation = world.nations[n];
          if (nation.isDefeated) continue;
          if (!organization.contains(nation.id)) continue;
          if (nation.atWarWith.isEmpty) continue;
          if (nation.warsDeclared == 0) continue;
          bool outmatched = false;
          final int mine = world.countControlledBy(nation.id);
          for (int e = 0; e < nation.atWarWith.length; e++) {
            final int theirs = world.countControlledBy(nation.atWarWith[e]);
            if (mine >= theirs * 2) {
              outmatched = true;
              break;
            }
          }
          final bool brokeWord = nation.reputationScore() < 0.7;
          if (!outmatched && !brokeWord) continue;
          organization.sanctioned.add(nation.id);
          nation.stability = math.max(0, nation.stability - sanctionStabilityDrain);
          world.events.append(SimEvent(world.tick, EventType.coalitionFormed, 0, nation.id, -1, -1,
              organization.id == 'UN' ? 1 : 0, -1, Visibility.publicAll));
        }
      }

      if (organization.kind == OrganizationKind.regional ||
          organization.kind == OrganizationKind.historical) {
        for (int m = 0; m < organization.members.length; m++) {
          final NationState? member = world.nation(organization.members[m]);
          if (member == null || member.isDefeated) continue;
          bool fightingItsOwn = false;
          for (int o = 0; o < organization.members.length; o++) {
            final int other = organization.members[o];
            if (other == member.id) continue;
            if (member.isAtWarWith(other)) {
              fightingItsOwn = true;
              break;
            }
          }
          if (!fightingItsOwn) continue;
          organization.suspended.add(member.id);
          if (member.stability > 5) member.stability = member.stability - 5;
        }
      }
    }
  }

  static double incomeMultiplier(WorldState world, int nation) {
    double multiplier = 1.0;
    for (int i = 0; i < world.organizations.length; i++) {
      final Organization organization = world.organizations[i];
      if (!organization.contains(nation)) continue;
      if (organization.isSuspended(nation)) continue;
      multiplier += organization.tradeBonus;
    }
    if (world.isSanctioned(nation)) multiplier *= sanctionIncomeFactor;
    return multiplier;
  }

  static int stabilityDrift(WorldState world, int nation) {
    int drift = 0;
    for (int i = 0; i < world.organizations.length; i++) {
      final Organization organization = world.organizations[i];
      if (!organization.contains(nation)) continue;
      if (organization.isSuspended(nation)) {
        drift -= 1;
        continue;
      }
      drift += organization.stabilityBonus;
    }
    return drift;
  }
}
