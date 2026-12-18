// Port of src/GrandStrategy.Sim/Diplomacy/CyberSystem.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class CyberTarget {
  static const int treasury = 0;
  static const int stability = 1;
  static const int exhaustion = 2;
}

class CyberSystem {
  static const int cost = 45;
  static const int treasurySteal = 60;
  static const int stabilityHit = 4;
  static const int exhaustionHit = 5;
  static const int discoveryGrievance = 30;

  static CommandResult attack(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final NationState? target = world.nation(command.targetNation);
    if (target == null || target.id == actor.id) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (command.textId < CyberTarget.treasury || command.textId > CyberTarget.exhaustion) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (actor.treasury < cost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= cost;

    final int kind = command.textId;
    double chance = 0.60 + (actor.stability - target.stability) / 400.0;
    if (chance < 0.25) chance = 0.25;
    if (chance > 0.85) chance = 0.85;
    final bool success = simulation.rng.nextDouble() < chance;

    if (!success) {
      target.grievances[actor.id] = math.min(255, target.grievances[actor.id] + discoveryGrievance);
      actor.stability = math.max(0, actor.stability - 2);
      world.events.append(SimEvent(world.tick, EventType.cyberAttack, actor.id, target.id, -1, -1,
          kind, -1, Visibility.publicAll));
      return CommandResult(CommandOutcome.accepted, command);
    }

    int effect;
    if (kind == CyberTarget.treasury) {
      final int taken = math.min(treasurySteal, math.max(0, target.treasury));
      target.treasury -= taken;
      actor.treasury += taken;
      effect = taken;
    } else if (kind == CyberTarget.stability) {
      effect = math.min(target.stability, stabilityHit);
      target.stability -= effect;
    } else {
      effect = math.min(100 - target.warExhaustion, exhaustionHit);
      target.warExhaustion += effect;
    }

    world.events.append(SimEvent(world.tick, EventType.cyberAttack, actor.id, target.id, -1, -1,
        kind, effect, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }
}
