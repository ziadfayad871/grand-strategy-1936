// Port of src/GrandStrategy.Sim/Diplomacy/EspionageSystem.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class SpyMission {
  static const int scout = 0;
  static const int sabotage = 1;
  static const int incite = 2;
}

class EspionageSystem {
  static const int missionCost = 15;

  static CommandResult fundRebels(Simulation simulation, SimCommand command, NationState actor) {
    const int cost = 25;
    final WorldState world = simulation.world;
    if (command.provinceId < 0 || command.provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[command.provinceId];
    if (province.controller == actor.id) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.treasury < cost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }

    actor.treasury -= cost;
    province.unrest = math.min(100, province.unrest + 25);
    world.events.append(SimEvent(world.tick, EventType.rebelFunded, actor.id, province.controller,
        province.id, -1, province.unrest, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult runMission(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    int provinceId = command.provinceId;
    if (provinceId == -1 && command.targetNation != 0) {
      final NationState? target = world.nation(command.targetNation);
      if (target == null || target.id == actor.id) {
        return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
      }
      provinceId = target.capitalProvince;
      if (provinceId < 0 ||
          provinceId >= world.provinces.length ||
          world.provinces[provinceId].controller != target.id) {
        provinceId = -1;
        for (int i = 0; i < world.provinces.length; i++) {
          if (world.provinces[i].controller == target.id) {
            provinceId = i;
            break;
          }
        }
      }
    }
    if (provinceId < 0 || provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[provinceId];
    if (province.controller == actor.id) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.treasury < missionCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    actor.treasury -= missionCost;

    final int mission = math.max(0, math.min(2, command.textId));
    final double successChance = 0.35 + actor.stability / 300.0;
    final bool success = simulation.rng.nextDouble() < successChance;

    if (!success) {
      actor.stability = math.max(0, actor.stability - 3);
      world.events.append(SimEvent(world.tick, EventType.spyExposed, actor.id, province.controller,
          province.id, -1, mission, -1, Visibility.publicAll));
      final NationState? victim = world.nation(province.controller);
      if (victim != null) {
        victim.grievances[actor.id] = math.min(255, victim.grievances[actor.id] + 40);
      }
      return CommandResult(CommandOutcome.accepted, command);
    }

    switch (mission) {
      case SpyMission.sabotage:
        province.fortification = math.max(0, province.fortification - 1);
        break;
      case SpyMission.incite:
        province.unrest = math.min(100, province.unrest + 20);
        break;
      default:
        break;
    }
    world.events.append(SimEvent(world.tick, EventType.spySucceeded, actor.id, province.controller,
        province.id, -1, mission, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }
}
