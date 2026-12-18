// Port of src/GrandStrategy.Sim/Diplomacy/InternationalCourt.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class InternationalCourt {
  static const double fineShare = 0.10;
  static const int minimumFine = 50;
  static const int filingCost = 20;
  static const int caseWindowTicks = 2 * 30 * 24;
  static const int defendantStabilityHit = 2;

  static int hasOpenCase(WorldState world, int plaintiff, int defendant) {
    for (int i = world.events.count - 1; i >= 0; i--) {
      final SimEvent record = world.events[i];
      if (record.type != EventType.treatyBroken) continue;
      if (record.actor != defendant || record.target != plaintiff) continue;
      if (world.tick - record.tick > caseWindowTicks) continue;
      // the C# returns the breach tick through an out parameter and a separate
      // bool, so a breach recorded at tick 0 or below is still a case; here the
      // return value is both the tick and the sentinel, so clamp it above -1
      return record.tick < 0 ? 0 : record.tick;
    }
    return -1;
  }

  static CommandResult file(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? plaintiff = world.nation(actor);
    final int defendantId = command.targetNation;
    final NationState? defendant = world.nation(defendantId);
    if (plaintiff == null || defendant == null || defendantId == actor) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }

    if (hasOpenCase(world, actor, defendantId) < 0) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (plaintiff.treasury < filingCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }

    plaintiff.treasury -= filingCost;
    int fine = math.max(minimumFine, _roundHalfEven(defendant.treasury * fineShare));
    if (fine > defendant.treasury) fine = defendant.treasury;
    defendant.treasury -= fine;
    plaintiff.treasury += fine;
    defendant.stability = math.max(0, defendant.stability - defendantStabilityHit);
    defendant.reputationLoss();
    world.events.append(SimEvent(world.tick, EventType.courtRuling, actor, defendantId, -1, -1,
        fine, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
