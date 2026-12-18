// Port of src/GrandStrategy.Sim/Diplomacy/Subjugation.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/subject.dart';
import 'diplomacy_system.dart';
import 'peace_terms.dart';

class Subjugation {
  static const int provinceRatioPercent = 150;
  static const int exhaustionNeeded = 40;
  static const int demandWindowTicks = 24 * 30;

  static bool wouldDemand(WorldState world, NationState? demander, NationState? target) {
    if (demander == null || target == null) return false;
    if (target.subject != SubjectKind.independent || target.overlord != Subjects.noOverlord) {
      return false;
    }
    if (!demander.isAtWarWith(target.id)) return false;
    if (demander.treasury < Subjects.demandCost) return false;
    final int mine = world.countControlledBy(demander.id);
    final int theirs = world.countControlledBy(target.id);
    if (theirs <= 0) return false;
    if (mine * 100 < theirs * provinceRatioPercent) return false;
    return target.warExhaustion >= exhaustionNeeded;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState demander = world.nations[i];
      if (demander.isDefeated || demander.id == world.playerNation) continue;
      if (demander.isHumanControlled && !demander.isAway) continue;
      for (int w = 0; w < demander.atWarWith.length; w++) {
        final NationState? target = world.nation(demander.atWarWith[w]);
        if (!wouldDemand(world, demander, target)) continue;
        if (target!.id == world.playerNation) {
          if (target.pendingDemandFrom != Subjects.noOverlord) break;
          target.pendingDemandFrom = demander.id;
          target.demandExpiresTick = world.tick + demandWindowTicks;
          world.events.append(SimEvent(world.tick, EventType.submissionDemanded, demander.id,
              target.id, -1, -1, SubjectKind.vassal, -1, Visibility.publicAll));
          break;
        }
        DiplomacySystem.demandSubmission(
            simulation,
            SimCommand(CommandType.demandSubmission, demander.id, world.tick,
                targetNation: target.id, provinceId: -1, armyId: -1, amount: SubjectKind.vassal),
            demander);
        break;
      }
    }
  }

  static void offerPeaceToPlayer(Simulation simulation) {
    final WorldState world = simulation.world;
    final NationState? player = world.nation(world.playerNation);
    if (player == null || player.pendingPeaceFrom != Subjects.noOverlord) return;
    if (player.pendingDemandFrom != Subjects.noOverlord) return;
    for (int w = 0; w < player.atWarWith.length; w++) {
      final NationState? enemy = world.nation(player.atWarWith[w]);
      if (enemy == null || enemy.isDefeated) continue;
      if (enemy.isHumanControlled && !enemy.isAway) continue;
      if (enemy.warExhaustion < 50) continue;
      final int mine = world.countControlledBy(player.id);
      final int theirs = world.countControlledBy(enemy.id);
      if (theirs > mine) continue;
      player.pendingPeaceFrom = enemy.id;
      player.peaceExpiresTick = world.tick + PeaceTerms.offerWindowTicks;
      world.events.append(SimEvent(world.tick, EventType.peaceOffered, enemy.id, player.id, -1, -1,
          PeaceTerm.white, -1, Visibility.publicAll));
      return;
    }
  }

  static void expirePeaceOffers(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.pendingPeaceFrom == Subjects.noOverlord) continue;
      if (nation.peaceExpiresTick <= 0 || world.tick < nation.peaceExpiresTick) continue;
      nation.pendingPeaceFrom = Subjects.noOverlord;
      nation.peaceExpiresTick = 0;
      world.events.append(SimEvent(world.tick, EventType.peaceRefused, 0, nation.id, -1, -1, 0, -1,
          Visibility.forNation(nation.id)));
    }
  }

  static void expireDemands(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.pendingDemandFrom == Subjects.noOverlord) continue;
      if (nation.demandExpiresTick <= 0 || world.tick < nation.demandExpiresTick) continue;
      final NationState? demander = world.nation(nation.pendingDemandFrom);
      nation.pendingDemandFrom = Subjects.noOverlord;
      nation.demandExpiresTick = 0;
      if (demander != null && !demander.isDefeated) {
        demander.grievances[nation.id] = math.min(255, demander.grievances[nation.id] + 40);
      }
      world.events.append(SimEvent(world.tick, EventType.submissionExpired,
          demander == null ? 0 : demander.id, nation.id, -1, -1, 0, -1, Visibility.publicAll));
    }
  }

  static void decayGrievances(WorldState world) {
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated) continue;
      if (nation.id != world.playerNation && !nation.isHumanControlled) continue;
      final Minister foreign = nation.ministers[3];
      if (foreign.competence < 65) continue;
      final int drop = foreign.competence >= 85 ? 2 : 1;
      for (int g = 0; g < nation.grievances.length; g++) {
        if (nation.grievances[g] == 0) continue;
        nation.grievances[g] = math.max(0, nation.grievances[g] - drop);
      }
    }
  }
}
