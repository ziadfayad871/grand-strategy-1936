// Port of src/GrandStrategy.Sim/Politics/FocusSystem.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/focus_tree.dart';

class FocusSystem {
  static const int progressPerMonth = 34;

  static bool isDone(NationState nation, int id) => (nation.focusesDone & (1 << id)) != 0;

  static bool canStart(NationState nation, Focus? focus, List<String> reasonArabic) {
    reasonArabic.clear();
    if (focus == null) {
      reasonArabic.add('مفيش تركيز بالرقم ده');
      return false;
    }
    if (isDone(nation, focus.id)) {
      reasonArabic.add('التركيز ده خلص خلاص');
      return false;
    }
    if (nation.focusId == focus.id) {
      reasonArabic.add('ده التركيز الشغال دلوقتي');
      return false;
    }
    if (nation.focusId != 0) {
      reasonArabic.add('فيه تركيز شغال، لازم يخلص الأول');
      return false;
    }
    if (focus.requires != 0 && !isDone(nation, focus.requires)) {
      final Focus? before = FocusTree.byId(focus.requires);
      reasonArabic.add('لازم ${before != null ? before.nameAr : 'التركيز اللي قبله'} الأول');
      return false;
    }
    return true;
  }

  static CommandResult start(Simulation simulation, SimCommand command, NationState? actor) {
    final Focus? focus = FocusTree.byId(command.textId);
    final List<String> reason = [];
    if (actor == null || !canStart(actor, focus, reason)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    actor.focusId = focus!.id;
    actor.focusProgress = 0;
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated) continue;
      if (nation.focusId == 0) continue;
      final Focus? focus = FocusTree.byId(nation.focusId);
      if (focus == null) {
        nation.focusId = 0;
        nation.focusProgress = 0;
        continue;
      }
      final int progress = nation.focusProgress + progressPerMonth;
      if (progress < 100) {
        nation.focusProgress = progress & 0xFF;
        continue;
      }
      nation.focusProgress = 0;
      nation.focusId = 0;
      nation.focusesDone |= 1 << focus.id;
      _apply(world, nation, focus);
      world.events.append(SimEvent(world.tick, EventType.focusCompleted, nation.id, 0, -1, -1, focus.id, -1,
          Visibility.publicAll));
    }
  }

  static void _apply(WorldState world, NationState nation, Focus focus) {
    if (focus.treasury != 0) nation.treasury += focus.treasury;
    if (focus.manpower != 0) nation.manpower += focus.manpower;
    if (focus.weapons != 0) nation.weapons += focus.weapons;
    if (focus.stability != 0) nation.stability = math.min(100, nation.stability + focus.stability);
    if (focus.research != 0) nation.researchProgress += focus.research;
    if (focus.armyMorale != 0 || focus.armyStrength != 0) {
      for (int a = 0; a < world.armies.length; a++) {
        final Army army = world.armies[a];
        if (army.nation != nation.id) continue;
        if (focus.armyMorale != 0) army.morale = math.min(100, army.morale + focus.armyMorale);
        if (focus.armyStrength != 0) army.strength += focus.armyStrength;
      }
    }
    if (focus.relation != 0) {
      for (int o = 1; o < world.nations.length; o++) {
        final NationState other = world.nations[o];
        if (other.id == nation.id || other.isDefeated) continue;
        world.setRelation(nation.id, other.id, world.relation(nation.id, other.id) + focus.relation);
      }
    }
  }
}
