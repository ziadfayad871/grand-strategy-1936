// Port of src/GrandStrategy.Sim/Diplomacy/DiplomacySystem.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../politics/faction_system.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/subject.dart';
import '../world_tables.dart';
import 'peace_terms.dart';
import 'war_score.dart';

class SimulationConfigConstants {
  static const int peaceTicks = 24 * 30 * 12;
  static const int truceTicks = 24 * 30 * 6;
}

class DiplomacySystem {
  static const int embassyCost = 120;
  static const int embassyOpeningGain = 5;
  static const int embassyMonthlyDrift = 1;
  static const int embassyCeiling = 80;
  static const int embassyClosingLoss = 10;
  static const int mediationCost = 80;
  static const int mediationGain = 12;
  static const int improveRelationsCost = 60;
  static const int improveRelationsGain = 6;
  static const int propagandaCost = 90;
  static const int propagandaStabilityLoss = 4;
  static const int propagandaRelationLoss = 10;
  static const int allianceInviteCost = 12;

  static Embassy? find(WorldState world, int owner, int host) {
    for (int i = 0; i < world.embassies.length; i++) {
      final Embassy embassy = world.embassies[i];
      if (embassy.owner == owner && embassy.host == host) return embassy;
    }
    return null;
  }

  static CommandResult openEmbassy(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final NationState? other = world.nation(command.targetNation);
    if (other == null || other.id == actor.id || other.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.isAtWarWith(other.id)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (find(world, actor.id, other.id) != null) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (world.relation(actor.id, other.id) <= -60) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.treasury < embassyCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= embassyCost;
    world.embassies.add(Embassy()
      ..owner = actor.id
      ..host = other.id
      ..sinceTick = world.tick);
    world.setRelation(actor.id, other.id, world.relation(actor.id, other.id) + embassyOpeningGain);
    world.events.append(SimEvent(world.tick, EventType.allianceFormed, actor.id, other.id, -1, -1, 0,
        -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult closeEmbassy(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int host = command.targetNation;
    for (int i = 0; i < world.embassies.length; i++) {
      if (world.embassies[i].owner != actor.id || world.embassies[i].host != host) continue;
      world.embassies.removeAt(i);
      world.setRelation(actor.id, host, world.relation(actor.id, host) - embassyClosingLoss);
      world.events.append(SimEvent(world.tick, EventType.treatyBroken, actor.id, host, -1, -1, 0, -1,
          Visibility.publicAll));
      return CommandResult(CommandOutcome.accepted, command);
    }
    return CommandResult(CommandOutcome.rejectedNotAllowed, command);
  }

  static CommandResult mediate(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final NationState? target = world.nation(command.targetNation);
    if (target == null || target.id == actor.id || target.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final NationState? goBetween = command.amount > 0 && command.amount < world.nations.length
        ? world.nation(command.amount)
        : null;
    if (goBetween == null || goBetween.id == actor.id || goBetween.id == target.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (find(world, actor.id, goBetween.id) == null) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (goBetween.isAtWarWith(target.id) || actor.isAtWarWith(goBetween.id)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (world.relation(goBetween.id, target.id) < 0) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.treasury < mediationCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= mediationCost;
    world.setRelation(actor.id, target.id, world.relation(actor.id, target.id) + mediationGain);
    world.events.append(SimEvent(world.tick, EventType.allianceFormed, actor.id, target.id, -1, -1,
        goBetween.id, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void monthlyDrift(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 0; i < world.embassies.length; i++) {
      final Embassy embassy = world.embassies[i];
      final int relation = world.relation(embassy.owner, embassy.host);
      if (relation >= embassyCeiling) continue;
      world.setRelation(embassy.owner, embassy.host, relation + embassyMonthlyDrift);
    }
  }

  static CommandResult improveRelations(
      Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final NationState? other = world.nation(command.targetNation);
    if (other == null || other.id == actor.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.treasury < improveRelationsCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= improveRelationsCost;
    world.setRelation(
        actor.id, other.id, world.relation(actor.id, other.id) + improveRelationsGain);
    world.events.append(SimEvent(world.tick, EventType.allianceFormed, actor.id, other.id, -1, -1, 0,
        -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult propaganda(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final NationState? other = world.nation(command.targetNation);
    if (other == null || other.id == actor.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.treasury < propagandaCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    if (actor.atWarWith.contains(other.id)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    actor.treasury -= propagandaCost;
    other.stability = math.max(0, other.stability - propagandaStabilityLoss);
    world.setRelation(
        actor.id, other.id, world.relation(actor.id, other.id) - propagandaRelationLoss);
    world.events.append(SimEvent(world.tick, EventType.spySucceeded, actor.id, other.id, -1, -1, 0,
        -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult declareWar(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int targetId = command.targetNation;
    final NationState? target = world.nation(targetId);
    if (target == null || targetId == 0 || targetId == actor.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.isAtWarWith(targetId)) {
      return CommandResult(CommandOutcome.rejectedAtWar, command);
    }
    final Treaty? truce = world.findTreaty(TreatyKind.truce, actor.id, targetId);
    if (truce != null && truce.isActive(world.tick)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.overlord != Subjects.noOverlord) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    final Alliance? actorBloc = world.allianceOf(actor.id);
    if (actorBloc != null && actorBloc.contains(targetId)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }

    final Treaty? nonAggression = world.findTreaty(TreatyKind.nonAggression, actor.id, targetId);
    if (nonAggression != null) _break(simulation, nonAggression, actor.id, targetId);

    if (!actor.atWarWith.contains(targetId)) actor.atWarWith.add(targetId);
    if (!target.atWarWith.contains(actor.id)) target.atWarWith.add(actor.id);
    actor.warsDeclared++;
    target.grievances[actor.id] = math.min(255, target.grievances[actor.id] + 60);
    final int goal = command.textId >= 0 && command.textId <= WarGoal.punish
        ? command.textId
        : WarGoal.conquest;
    world.wars.add(War()
      ..id = world.wars.length
      ..attacker = actor.id
      ..defender = targetId
      ..startTick = world.tick
      ..goal = goal
      ..goalProvince = command.provinceId);

    world.events.append(SimEvent(world.tick, EventType.warDeclared, actor.id, targetId, -1, -1, 0,
        -1, Visibility.publicAll));
    _dragAlliesIntoWar(world, actor, target);
    _dragVassalsIntoWar(world, actor, target);
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void _dragAlliesIntoWar(WorldState world, NationState actor, NationState target) {
    final Alliance? defenderBloc = world.allianceOf(target.id);
    if (defenderBloc != null) {
      for (int i = 0; i < defenderBloc.members.length; i++) {
        final NationState? ally = world.nation(defenderBloc.members[i]);
        if (ally == null || ally.isDefeated || ally.id == target.id) continue;
        if (!ally.atWarWith.contains(actor.id)) ally.atWarWith.add(actor.id);
        if (!actor.atWarWith.contains(ally.id)) actor.atWarWith.add(ally.id);
      }
    }
    final Alliance? attackerBloc = world.allianceOf(actor.id);
    if (attackerBloc != null) {
      for (int i = 0; i < attackerBloc.members.length; i++) {
        final NationState? ally = world.nation(attackerBloc.members[i]);
        if (ally == null || ally.isDefeated || ally.id == actor.id) continue;
        if (!ally.atWarWith.contains(target.id)) ally.atWarWith.add(target.id);
        if (!target.atWarWith.contains(ally.id)) target.atWarWith.add(ally.id);
      }
    }
  }

  static void _dragVassalsIntoWar(WorldState world, NationState actor, NationState target) {
    for (int i = 1; i < world.nations.length; i++) {
      final NationState subject = world.nations[i];
      if (subject.isDefeated) continue;
      if (subject.overlord != actor.id) continue;
      if (!Subjects.fightsForOverlord(subject.subject)) continue;
      if (!subject.atWarWith.contains(target.id)) subject.atWarWith.add(target.id);
      if (!target.atWarWith.contains(subject.id)) target.atWarWith.add(subject.id);
    }
  }

  static CommandResult demandSubmission(
      Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int targetId = command.targetNation;
    final NationState? target = world.nation(targetId);
    if (target == null || targetId == 0 || targetId == actor.id || target.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (!Subjects.isValid(command.amount) || command.amount == SubjectKind.independent) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (target.subject != SubjectKind.independent || target.overlord != Subjects.noOverlord) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.overlord != Subjects.noOverlord) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }

    final bool atWar = actor.isAtWarWith(targetId);
    final int mine = world.countControlledBy(actor.id);
    final int theirs = world.countControlledBy(targetId);
    if (!atWar && mine < theirs * 2) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.treasury < Subjects.demandCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }

    actor.treasury -= Subjects.demandCost;
    target.subject = command.amount;
    target.overlord = actor.id;
    target.grievances[actor.id] = math.min(255, target.grievances[actor.id] + 40);
    if (atWar) signPeace(simulation, actor.id, targetId);
    world.events.append(SimEvent(world.tick, EventType.subjectDeclared, actor.id, targetId, -1, -1,
        command.amount, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult offerPeace(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int targetId = command.targetNation;
    final NationState? target = world.nation(targetId);
    if (target == null || !actor.isAtWarWith(targetId)) {
      return CommandResult(CommandOutcome.rejectedNotAtWar, command);
    }

    final int term = PeaceTerms.isValid(command.amount) ? command.amount : PeaceTerm.white;
    final int tribute = command.textId;
    final int cede = command.provinceId;
    final (bool accepts, int _, int _) =
        wouldAcceptTerms(simulation, actor, target, term, tribute, cede);
    if (term == PeaceTerm.tribute) {
      if (tribute <= 0 || actor.treasury < tribute) {
        return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
      }
    }
    if (term == PeaceTerm.cedeProvince) {
      if (cede < 0 || cede >= world.provinces.length) {
        return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
      }
      final ProvinceState province = world.provinces[cede];
      if (province.owner != actor.id || province.controller != actor.id || province.isCapital) {
        return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
      }
    }

    if (term == PeaceTerm.truce) {
      if (!accepts) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
      signTruce(simulation, actor.id, targetId);
      world.events.append(SimEvent(world.tick, EventType.truceSigned, actor.id, targetId, -1, -1,
          0, -1, Visibility.publicAll));
      return CommandResult(CommandOutcome.accepted, command);
    }

    if (!accepts) return CommandResult(CommandOutcome.rejectedNotAllowed, command);

    if (term == PeaceTerm.tribute) {
      actor.treasury -= tribute;
      target.treasury += tribute;
    } else if (term == PeaceTerm.cedeProvince) {
      final ProvinceState province = world.provinces[cede];
      province.owner = target.id;
      province.controller = target.id;
      province.occupiedSince = -1;
      province.occupiedFrom = 255;
      target.grievances[actor.id] = math.max(0, target.grievances[actor.id] - 20);
    }

    signPeace(simulation, actor.id, targetId, term, cede);
    return CommandResult(CommandOutcome.accepted, command);
  }

  static bool wouldAcceptPeace(Simulation simulation, NationState responder, NationState other) {
    final WorldState world = simulation.world;
    if (responder.warExhaustion >= 40) return true;
    final int mine = world.countControlledBy(responder.id);
    final int theirs = world.countControlledBy(other.id);
    if (mine * 3 < theirs) return true;
    if (responder.treasury <= 0 && mine < theirs) return true;
    return false;
  }

  static void signTruce(Simulation simulation, int a, int b) {
    final WorldState world = simulation.world;
    final NationState? first = world.nation(a);
    final NationState? second = world.nation(b);
    if (first != null && first.atWarWith.remove(b)) FactionSystem.onPeaceMade(first);
    if (second != null && second.atWarWith.remove(a)) FactionSystem.onPeaceMade(second);
    final War? ended = world.findWar(a, b);
    if (ended != null) ended.endTick = world.tick;
    world.treaties.add(Treaty()
      ..id = world.nextTreatyId++
      ..kind = TreatyKind.truce
      ..a = a
      ..b = b
      ..sinceTick = world.tick
      ..expiryTick = world.tick + SimulationConfigConstants.truceTicks
      ..brokenBy = 255
      ..brokenTick = -1);
  }

  static (bool, int, int) wouldAcceptTerms(
      Simulation simulation, NationState offerer, NationState target, int term, int tribute, int cede) {
    final WorldState world = simulation.world;
    final War? war = world.findWar(offerer.id, target.id);
    final int score = WarScore.forWar(simulation, war, offerer.id);
    final int demand = WarScore.demand(simulation, war, term, cede);
    final int theirScore = 100 - score;
    final int tired = target.warExhaustion;
    if (term == PeaceTerm.truce) {
      if (theirScore >= 65 && tired < 30) return (false, score, demand);
      return (score >= 15 || tired >= 30, score, demand);
    }
    if (term == PeaceTerm.white) return (score >= demand || tired >= 40, score, demand);
    if (term == PeaceTerm.tribute) {
      return (score >= demand || (score >= 10 && tired >= 40), score, demand);
    }
    return (score >= demand, score, demand);
  }

  static void signPeace(Simulation simulation, int a, int b,
      [int term = PeaceTerm.white, int province = -1]) {
    final WorldState world = simulation.world;
    final NationState? first = world.nation(a);
    final NationState? second = world.nation(b);
    if (first != null && first.atWarWith.remove(b)) FactionSystem.onPeaceMade(first);
    if (second != null && second.atWarWith.remove(a)) FactionSystem.onPeaceMade(second);
    final War? ended = world.findWar(a, b);
    if (ended != null) ended.endTick = world.tick;
    world.treaties.add(Treaty()
      ..id = world.nextTreatyId++
      ..kind = TreatyKind.peace
      ..a = a
      ..b = b
      ..sinceTick = world.tick
      ..expiryTick = world.tick + SimulationConfigConstants.peaceTicks
      ..brokenBy = 255
      ..brokenTick = -1);
    world.events.append(SimEvent(world.tick, EventType.peaceSigned, a, b, province, -1, term, -1,
        Visibility.publicAll));
  }

  static CommandResult acceptPeace(Simulation simulation, SimCommand command, NationState actor) {
    return offerPeace(simulation, command, actor);
  }

  static CommandResult proposeAlliance(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int targetId = command.targetNation;
    final NationState? target = world.nation(targetId);
    if (target == null || targetId == 0 || targetId == actor.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.isAtWarWith(targetId) || actor.isAlliedWith(targetId)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (target.grievances[actor.id] > 80 || target.reputationScore() < 0.4) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }

    if (!actor.allies.contains(targetId)) actor.allies.add(targetId);
    if (!target.allies.contains(actor.id)) target.allies.add(actor.id);
    world.treaties.add(Treaty()
      ..id = world.nextTreatyId++
      ..kind = TreatyKind.alliance
      ..a = actor.id
      ..b = targetId
      ..sinceTick = world.tick
      ..expiryTick = -1
      ..brokenBy = 255
      ..brokenTick = -1);
    world.events.append(SimEvent(world.tick, EventType.allianceFormed, actor.id, targetId, -1, -1,
        0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult acceptAlliance(Simulation simulation, SimCommand command, NationState actor) {
    return proposeAlliance(simulation, command, actor);
  }

  static CommandResult inviteToAlliance(
      Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int targetId = command.targetNation;
    final NationState? target = world.nation(targetId);
    if (target == null || targetId == 0 || targetId == actor.id || target.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final Alliance? bloc = world.allianceOf(actor.id);
    if (bloc == null) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (bloc.contains(targetId)) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (world.allianceOf(targetId) != null) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.treasury < allianceInviteCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= allianceInviteCost;

    bool atWarWithMember = false;
    for (int i = 0; i < bloc.members.length; i++) {
      if (target.isAtWarWith(bloc.members[i])) {
        atWarWithMember = true;
        break;
      }
    }
    final bool accepts = !atWarWithMember &&
        target.grievances[actor.id] <= 60 &&
        !actor.isAtWarWith(targetId) &&
        Alliances.power(world, bloc) >= world.countControlledBy(targetId) * 2;

    if (!accepts) {
      target.grievances[actor.id] = math.min(255, target.grievances[actor.id] + 6);
      world.events.append(SimEvent(world.tick, EventType.treatyBroken, actor.id, targetId, -1, -1,
          0, -1, Visibility.publicAll));
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }

    bloc.members.add(targetId);
    if (!actor.allies.contains(targetId)) actor.allies.add(targetId);
    if (!target.allies.contains(actor.id)) target.allies.add(actor.id);
    world.events.append(SimEvent(world.tick, EventType.allianceFormed, actor.id, targetId, -1, -1,
        0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult aidAlly(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int targetId = command.targetNation;
    final NationState? target = world.nation(targetId);
    if (target == null || targetId == 0 || targetId == actor.id || target.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final Alliance? bloc = world.allianceOf(actor.id);
    if (bloc == null || !bloc.contains(targetId)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    final int amount = command.amount;
    if (amount <= 0) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    final bool weapons = command.textId == 1;
    if (weapons) {
      if (actor.weapons < amount) {
        return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
      }
      actor.weapons -= amount;
      target.weapons += amount;
    } else {
      if (actor.treasury < amount) {
        return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
      }
      actor.treasury -= amount;
      target.treasury += amount;
    }
    target.grievances[actor.id] = math.max(0, target.grievances[actor.id] - amount ~/ 4);
    if (target.stability < 100) target.stability = math.min(100, target.stability + 1);
    world.events.append(SimEvent(world.tick, EventType.tributePaid, actor.id, targetId, -1, -1,
        amount, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult breakTreaty(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int targetId = command.targetNation;
    Treaty? treaty;
    for (int i = 0; i < world.treaties.length; i++) {
      final Treaty candidate = world.treaties[i];
      if (candidate.isBroken || !candidate.involves(actor.id) || !candidate.involves(targetId)) {
        continue;
      }
      treaty = candidate;
      break;
    }
    if (treaty == null) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    _break(simulation, treaty, actor.id, targetId);
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void _break(Simulation simulation, Treaty treaty, int breaker, int victimId) {
    final WorldState world = simulation.world;
    treaty.brokenBy = breaker;
    treaty.brokenTick = world.tick;
    final NationState? victim = world.nation(victimId);
    final NationState? breakerNation = world.nation(breaker);
    if (breakerNation != null) {
      breakerNation.treatyBreaks++;
      breakerNation.allies.remove(victimId);
    }
    if (victim != null) {
      victim.allies.remove(breaker);
      victim.grievances[breaker] = math.min(255, victim.grievances[breaker] + 90);
      if (treaty.kind == TreatyKind.alliance) breakerNation?.allyBetrayals++;
    }
    world.events.append(SimEvent(world.tick, EventType.treatyBroken, breaker, victimId, -1, -1,
        treaty.kind, -1, Visibility.publicAll));
  }

  static CommandResult offerTribute(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final NationState? target = world.nation(command.targetNation);
    if (target == null || command.amount <= 0 || actor.treasury < command.amount) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= command.amount;
    target.treasury += command.amount;
    target.grievances[actor.id] = math.max(0, target.grievances[actor.id] - 20);
    world.events.append(SimEvent(world.tick, EventType.tributePaid, actor.id, target.id, -1, -1,
        command.amount, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }
}
