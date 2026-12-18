// Port of src/GrandStrategy.Sim/Military/AirForce.cs (AirWing state is in sim_model.dart).
import 'dart:math' as math;

import '../commands.dart';
import '../science/research.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/base_system.dart';

class AirMission {
  static const int superiority = 1;
  static const int interdiction = 2;

  static bool isValid(int mission) => mission >= superiority && mission <= interdiction;

  static String name(int mission) => mission == interdiction ? 'Interdiction' : 'Superiority';
}

class AirSystem {
  static const int planesPerBuild = 10;
  static const int planeCost = 5;
  static const int combatPercent = 8;
  static const int interdictionSupplyCut = 30;
  static const int reachHops = 3;
  static const int maxPlanesPerWing = 200;

  static AirWing? find(WorldState world, int wingId) {
    for (int i = 0; i < world.airWings.length; i++) {
      if (world.airWings[i].id == wingId) return world.airWings[i];
    }
    return null;
  }

  static List<AirWing> of(WorldState world, int nation) {
    final List<AirWing> result = [];
    for (int i = 0; i < world.airWings.length; i++) {
      if (world.airWings[i].nation == nation) result.add(world.airWings[i]);
    }
    return result;
  }

  static bool hasRunway(WorldState world, int provinceId, int nation) {
    final MilitaryBase? basing = BaseSystem.at(world, provinceId);
    return basing != null && basing.owner == nation && basing.kind == BaseKind.air;
  }

  static CommandResult build(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? nation = world.nation(actor);
    if (nation == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    final int provinceId = command.provinceId;
    if (provinceId < 0 || provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (!hasRunway(world, provinceId, actor)) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    const int cost = planesPerBuild * planeCost;
    if (nation.treasury < cost) return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);

    nation.treasury -= cost;
    AirWing? existing;
    for (int i = 0; i < world.airWings.length; i++) {
      if (world.airWings[i].provinceId == provinceId && world.airWings[i].nation == actor) {
        existing = world.airWings[i];
      }
    }
    if (existing != null) {
      existing.planes = math.min(maxPlanesPerWing, existing.planes + planesPerBuild);
      return CommandResult(CommandOutcome.accepted, command, existing.id);
    }
    final AirWing wing = AirWing()
      ..id = world.nextWingId++
      ..nation = actor
      ..provinceId = provinceId
      ..planes = planesPerBuild;
    world.airWings.add(wing);
    world.events.append(SimEvent(world.tick, EventType.wingFormed, actor, 0, provinceId, -1, wing.id, -1,
        Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command, wing.id);
  }

  static CommandResult setMission(Simulation simulation, SimCommand command, int actor) {
    final AirWing? wing = find(simulation.world, command.armyId);
    if (wing == null || wing.nation != actor) return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    if (!AirMission.isValid(command.amount)) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    wing.mission = command.amount & 0xFF;
    return CommandResult(CommandOutcome.accepted, command, wing.id);
  }

  static CommandResult disband(Simulation simulation, SimCommand command, int actor) {
    final AirWing? wing = find(simulation.world, command.armyId);
    if (wing == null || wing.nation != actor) return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    simulation.world.airWings.remove(wing);
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void tick(Simulation simulation) {
    final WorldState world = simulation.world;
    if (world.airWings.isEmpty) return;
    for (int i = 0; i < world.airWings.length; i++) {
      final AirWing attacker = world.airWings[i];
      if (attacker.planes <= 0) continue;
      for (int j = 0; j < world.airWings.length; j++) {
        if (i == j) continue;
        final AirWing defender = world.airWings[j];
        if (defender.planes <= 0) continue;
        if (defender.provinceId != attacker.provinceId) continue;
        final NationState? a = world.nation(attacker.nation);
        final NationState? b = world.nation(defender.nation);
        if (a == null || b == null || !a.isAtWarWith(b.id)) continue;
        final double aPower = attacker.planes *
            (attacker.mission == AirMission.superiority ? 1.0 : 0.5) *
            ResearchSystem.airMultiplier(world, attacker.nation);
        final double bPower = defender.planes *
            (defender.mission == AirMission.superiority ? 1.0 : 0.5) *
            ResearchSystem.airMultiplier(world, defender.nation);
        final double total = aPower + bPower;
        if (total <= 0) continue;
        final int aLoss = math.max(1, (attacker.planes * (bPower / total) * 0.20).round());
        final int bLoss = math.max(1, (defender.planes * (aPower / total) * 0.20).round());
        attacker.planes = math.max(0, attacker.planes - aLoss);
        defender.planes = math.max(0, defender.planes - bLoss);
        world.events.append(SimEvent(world.tick, EventType.airBattle, attacker.nation, defender.nation,
            attacker.provinceId, -1, aLoss + bLoss, -1, Visibility.publicAll));
        if (defender.planes <= 0) world.airWings.remove(defender);
        if (attacker.planes <= 0) {
          world.airWings.remove(attacker);
          break;
        }
      }
    }
  }

  static double combatMultiplier(Simulation simulation, int nation, int provinceId) {
    final WorldState world = simulation.world;
    if (world.airWings.isEmpty) return 1.0;
    for (int i = 0; i < world.airWings.length; i++) {
      final AirWing wing = world.airWings[i];
      if (wing.nation != nation || wing.planes <= 0) continue;
      if (wing.mission != AirMission.superiority) continue;
      if (BaseSystem.hopsBetween(simulation, wing.provinceId, provinceId, reachHops) >= 0) {
        return 1.0 + combatPercent / 100.0;
      }
    }
    return 1.0;
  }

  static int interdictionCut(Simulation simulation, int controller, int provinceId) {
    final WorldState world = simulation.world;
    if (world.airWings.isEmpty) return 0;
    final NationState? owner = world.nation(controller);
    if (owner == null) return 0;
    int cut = 0;
    for (int i = 0; i < world.airWings.length; i++) {
      final AirWing wing = world.airWings[i];
      if (wing.planes <= 0 || wing.mission != AirMission.interdiction) continue;
      if (!owner.isAtWarWith(wing.nation)) continue;
      if (BaseSystem.hopsBetween(simulation, wing.provinceId, provinceId, reachHops) >= 0) {
        cut += interdictionSupplyCut;
        if (cut >= interdictionSupplyCut) return interdictionSupplyCut;
      }
    }
    return cut;
  }
}
