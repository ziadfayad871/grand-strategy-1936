// Port of src/GrandStrategy.Sim/Politics/Betrayal.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class Betrayal {
  static const int loyaltyToListen = 20;
  static const int loyaltyToLeave = 10;
  static const double defectChance = 0.06;
  static const int giftCost = 40;
  static const int giftLoyalty = 12;
  static const int ministerTreasuryLoss = 4;
  static const int ministerStabilityLoss = 5;
  static const int generalStabilityLoss = 8;

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated) continue;
      final bool underPressure = nation.warExhaustion > 40 || nation.stability < 40;

      for (int g = 0; g < world.generals.length; g++) {
        final General general = world.generals[g];
        if (general.nation != nation.id) continue;
        if (!underPressure && general.loyalty < 100 && simulation.rng.nextDouble() < 0.35) {
          general.loyalty++;
        }
        if (general.loyalty > loyaltyToLeave) continue;
        if (nation.atWarWith.isEmpty) continue;
        if (simulation.rng.nextDouble() >= defectChance) continue;
        _defect(simulation, nation, general);
      }

      for (int m = 0; m < nation.ministers.length; m++) {
        final Minister minister = nation.ministers[m];
        if (minister.loyalty > loyaltyToLeave) continue;
        if (simulation.rng.nextDouble() >= defectChance) continue;
        _sellOut(world, nation, m);
      }
    }
  }

  static void _defect(Simulation simulation, NationState nation, General general) {
    final WorldState world = simulation.world;
    final int enemy = nation.atWarWith[0];
    Army? army;
    for (int a = 0; a < world.armies.length; a++) {
      if (world.armies[a].generalId != general.id) continue;
      army = world.armies[a];
      break;
    }
    general.nation = enemy;
    general.loyalty = 60;
    general.refused = false;
    if (army != null) {
      army.nation = enemy;
      army.strength = math.max(1, army.strength - army.strength ~/ 5);
      nation.armyIds.remove(army.id);
      final NationState? receiver = world.nation(enemy);
      if (receiver != null) receiver.armyIds.add(army.id);
    }
    nation.stability = math.max(0, nation.stability - generalStabilityLoss);
    world.events.append(SimEvent(world.tick, EventType.generalDefected, nation.id, enemy, -1, -1,
        general.id, -1, Visibility.publicAll));
  }

  static void _sellOut(WorldState world, NationState nation, int portfolio) {
    final int loss = math.max(10, nation.treasury * ministerTreasuryLoss ~/ 100);
    nation.treasury = math.max(0, nation.treasury - loss);
    nation.stability = math.max(0, nation.stability - ministerStabilityLoss);
    nation.ministers[portfolio] =
        Minister(math.max(20, nation.ministers[portfolio].competence - 15), 55);
    world.events.append(SimEvent(world.tick, EventType.ministerDefected, nation.id, 0, -1, -1,
        portfolio, -1, Visibility.forNation(nation.id)));
  }

  static CommandResult gift(Simulation simulation, SimCommand command, NationState actor) {
    if (actor.treasury < giftCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    if (command.amount == 1) {
      if (command.textId < 0 || command.textId >= actor.ministers.length) {
        return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
      }
      final Minister minister = actor.ministers[command.textId];
      minister.loyalty = math.min(100, minister.loyalty + giftLoyalty);
    } else if (command.amount == 2) {
      General? general;
      for (int g = 0; g < simulation.world.generals.length; g++) {
        if (simulation.world.generals[g].id == command.textId) {
          general = simulation.world.generals[g];
          break;
        }
      }
      if (general == null || general.nation != actor.id) {
        return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
      }
      general.loyalty = math.min(100, general.loyalty + giftLoyalty);
      general.refused = false;
    } else {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    actor.treasury -= giftCost;
    return CommandResult(CommandOutcome.accepted, command);
  }

  static int atRisk(WorldState world, int nation) {
    int count = 0;
    final NationState? state = world.nation(nation);
    if (state == null) return 0;
    for (int m = 0; m < state.ministers.length; m++) {
      if (state.ministers[m].loyalty <= loyaltyToListen) count++;
    }
    for (int g = 0; g < world.generals.length; g++) {
      if (world.generals[g].nation == nation && world.generals[g].loyalty <= loyaltyToListen) {
        count++;
      }
    }
    return count;
  }
}
