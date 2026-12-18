// Port of src/GrandStrategy.Sim/Economy/CentralBank.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_model.dart';
import '../simulation.dart';

class CentralBank {
  static const int neutralRate = 8;
  static const int baseInflation = 6;
  static const int deficitInflation = 6;
  static const int inflationStep = 1;
  static const int highInflation = 15;

  static double incomeMultiplier(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    if (state == null) return 1.0;
    final double multiplier = 1.0 - state.inflation / 200.0;
    return multiplier < 0.5 ? 0.5 : multiplier;
  }

  static void monthly(WorldState world) {
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      if (nation.isDefeated) continue;
      int target = baseInflation + (nation.treasury < 0 ? deficitInflation : 0) - (nation.interestRate - neutralRate);
      if (target < 0) target = 0;
      if (target > 40) target = 40;
      if (nation.inflation < target) {
        nation.inflation = math.min(target, nation.inflation + inflationStep);
      } else if (nation.inflation > target) {
        nation.inflation = math.max(target, nation.inflation - inflationStep);
      }
      nation.inflationHistory.add(nation.inflation);
      while (nation.inflationHistory.length > 12) {
        nation.inflationHistory.removeAt(0);
      }
      if (nation.inflation > highInflation) {
        nation.stability = math.max(0, nation.stability - 1);
      }
    }
  }

  static CommandResult setRate(Simulation simulation, SimCommand command, NationState? actor) {
    if (actor == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    if (command.amount < 0 || command.amount > 20) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    actor.interestRate = command.amount & 0xFF;
    return CommandResult(CommandOutcome.accepted, command);
  }
}
