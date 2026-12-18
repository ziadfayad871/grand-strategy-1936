// Port of src/GrandStrategy.Sim/Politics/PressSystem.cs (PressItem state is in sim_model.dart).
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class PressSystem {
  static const int prices = 0;
  static const int war = 1;
  static const int unrest = 2;
  static const int corruption = 3;
  static const int kindCount = 4;
  static const int addressCost = 60;
  static const int addressStability = 3;
  static const int muzzleCost = 30;
  static const int muzzleStability = 2;
  static const int monthlyStabilityLoss = 1;

  static const List<String> namesArabic = ['غلاء الأسعار', 'الحرب', 'الاضطراب', 'الفساد'];

  static String nameArabicOf(int kind) => kind >= 0 && kind < namesArabic.length ? namesArabic[kind] : '-';

  static List<PressItem> forNation(WorldState world, int nation) {
    final List<PressItem> list = [];
    for (int i = 0; i < world.press.length; i++) {
      if (world.press[i].nation == nation) list.add(world.press[i]);
    }
    return list;
  }

  static void recompute(WorldState world, NationState nation) {
    int unrestSum = 0, held = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != nation.id) continue;
      unrestSum += province.unrest;
      held++;
    }
    final int averageUnrest = held > 0 ? unrestSum ~/ held : 0;

    final int pricesHeat = nation.taxRate > 50 ? (nation.taxRate - 50) * 2 : 0;
    final int warHeat = nation.warExhaustion;
    final int unrestHeat = averageUnrest > 40 ? (averageUnrest - 40) * 2 : 0;
    final double reputation = nation.reputationScore();
    final int corruptionHeat = reputation < 0.5 ? _roundHalfEven((0.5 - reputation) * 200) : 0;

    _set(world, nation.id, prices, math.min(100, pricesHeat));
    _set(world, nation.id, war, math.min(100, warHeat));
    _set(world, nation.id, unrest, math.min(100, unrestHeat));
    _set(world, nation.id, corruption, math.min(100, corruptionHeat));
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }

  static void _set(WorldState world, int nation, int kind, int heat) {
    PressItem? found;
    for (int i = 0; i < world.press.length; i++) {
      if (world.press[i].nation != nation || world.press[i].kind != kind) continue;
      found = world.press[i];
      break;
    }
    if (heat <= 0) {
      if (found != null) world.press.remove(found);
      return;
    }
    if (found == null) {
      found = PressItem()
        ..nation = nation
        ..kind = kind
        ..sinceTick = world.tick;
      world.press.add(found);
    }
    found.heat = heat;
  }

  static void monthly(WorldState world) {
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated) continue;
      recompute(world, nation);
      int stories = 0;
      for (int i = 0; i < world.press.length; i++) {
        if (world.press[i].nation == nation.id) stories++;
      }
      if (stories == 0) {
        nation.stability = math.min(100, nation.stability + 1);
        continue;
      }
      nation.stability = math.max(0, nation.stability - stories * monthlyStabilityLoss);
    }
  }

  static CommandResult address(Simulation simulation, SimCommand command, NationState? actor) {
    final WorldState world = simulation.world;
    if (actor == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    if (forNation(world, actor.id).isEmpty) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (actor.treasury < addressCost) return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    actor.treasury -= addressCost;
    actor.stability = math.min(100, actor.stability + addressStability);
    _clear(world, actor.id);
    world.events.append(SimEvent(world.tick, EventType.situationRaised, actor.id, 0, -1, -1, 0, -1,
        Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult muzzle(Simulation simulation, SimCommand command, NationState? actor) {
    final WorldState world = simulation.world;
    if (actor == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    if (forNation(world, actor.id).isEmpty) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (actor.treasury < muzzleCost) return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    actor.treasury -= muzzleCost;
    actor.stability = math.max(0, actor.stability - muzzleStability);
    actor.pressMuzzles++;
    _clear(world, actor.id);
    world.events.append(SimEvent(world.tick, EventType.spyExposed, actor.id, 0, -1, -1, 0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void _clear(WorldState world, int nation) {
    for (int i = world.press.length - 1; i >= 0; i--) {
      if (world.press[i].nation == nation) world.press.removeAt(i);
    }
  }
}
