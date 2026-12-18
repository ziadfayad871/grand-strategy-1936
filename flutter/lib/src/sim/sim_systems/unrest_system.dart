// Port of src/GrandStrategy.Sim/Simulation/UnrestSystem.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class UnrestSystem {
  static const int riotThreshold = 70;
  static const int revolutionThreshold = 85;
  static const int suppressCost = 15;
  static const int suppressAmount = 20;
  static const int riotUnrestGain = 5;
  static const int riotStabilityHit = 1;
  static const int martialStabilityCost = 1;

  static void daily(Simulation simulation) {
    final WorldState world = simulation.world;
    if (world.tick % 24 != 0) return;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller == 0) continue;
      if (province.unrest < riotThreshold) continue;
      final NationState? owner = world.nation(province.controller);
      if (owner == null) continue;
      if (simulation.rng.nextDouble() < 0.02) {
        province.unrest = math.min(100, province.unrest + riotUnrestGain);
        owner.stability = math.max(0, owner.stability - riotStabilityHit);
        world.events.append(SimEvent(world.tick, EventType.riot, owner.id, owner.id, i, -1, province.unrest, -1,
            Visibility.publicAll));
      }
      if (province.unrest >= revolutionThreshold && owner.stability <= 20 && simulation.rng.nextDouble() < 0.005) {
        province.controller = 0;
        province.unrest = 100;
        world.events.append(SimEvent(world.tick, EventType.revolution, owner.id, 0, i, -1, owner.stability, -1,
            Visibility.publicAll));
      }
    }
  }

  static CommandResult suppress(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? nation = world.nation(actor);
    if (nation == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    final int provinceId = command.provinceId;
    if (provinceId < 0 || provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[provinceId];
    if (province.controller != actor) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (nation.treasury < suppressCost) return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    nation.treasury -= suppressCost;
    province.unrest = math.max(0, province.unrest - suppressAmount);
    nation.stability = math.max(0, nation.stability - martialStabilityCost);
    world.events.append(SimEvent(world.tick, EventType.unrestSuppressed, actor, actor, provinceId, -1,
        province.unrest, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }
}
