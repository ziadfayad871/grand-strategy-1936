// Port of src/GrandStrategy.Sim/Economy/TradeSystem.cs (Sanction/TradePact state in sim_model.dart).
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class TradeSystem {
  static const double sanctionedLoss = 0.20;
  static const double imposerCost = 0.05;
  static const double pactGain = 0.08;

  static bool isSanctionedBy(WorldState world, int target, int imposer) {
    for (int i = 0; i < world.sanctions.length; i++) {
      if (world.sanctions[i].target == target && world.sanctions[i].imposer == imposer) return true;
    }
    return false;
  }

  static bool hasPact(WorldState world, int a, int b) {
    for (int i = 0; i < world.tradePacts.length; i++) {
      final TradePact pact = world.tradePacts[i];
      if ((pact.first == a && pact.second == b) || (pact.first == b && pact.second == a)) return true;
    }
    return false;
  }

  static double incomeMultiplier(WorldState world, int nation) {
    double multiplier = 1.0;
    for (int i = 0; i < world.sanctions.length; i++) {
      final Sanction sanction = world.sanctions[i];
      if (sanction.target == nation) {
        multiplier -= sanctionedLoss;
      } else if (sanction.imposer == nation) {
        multiplier -= imposerCost;
      }
    }
    for (int i = 0; i < world.tradePacts.length; i++) {
      final TradePact pact = world.tradePacts[i];
      if (pact.first == nation || pact.second == nation) multiplier += pactGain;
    }
    return math.max(0.2, multiplier);
  }

  static CommandResult impose(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final int target = command.targetNation;
    if (target == 0 || target == actor || target >= world.nations.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (isSanctionedBy(world, target, actor)) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    world.sanctions.add(Sanction()
      ..imposer = actor
      ..target = target
      ..sinceTick = world.tick);
    world.events.append(SimEvent(world.tick, EventType.sanctionsImposed, actor, target, -1, -1, 0, -1,
        Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult lift(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final int target = command.targetNation;
    for (int i = 0; i < world.sanctions.length; i++) {
      if (world.sanctions[i].imposer != actor || world.sanctions[i].target != target) continue;
      world.sanctions.removeAt(i);
      world.events.append(SimEvent(world.tick, EventType.sanctionsLifted, actor, target, -1, -1, 0, -1,
          Visibility.publicAll));
      return CommandResult(CommandOutcome.accepted, command);
    }
    return CommandResult(CommandOutcome.rejectedNotAllowed, command);
  }

  static CommandResult signPact(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final int other = command.targetNation;
    if (other == 0 || other == actor || other >= world.nations.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (hasPact(world, actor, other)) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    final NationState? nation = world.nation(actor);
    if (nation != null && nation.isAtWarWith(other)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    world.tradePacts.add(TradePact()
      ..first = actor
      ..second = other
      ..sinceTick = world.tick);
    world.events.append(SimEvent(world.tick, EventType.tradePactSigned, actor, other, -1, -1, 0, -1,
        Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }
}
