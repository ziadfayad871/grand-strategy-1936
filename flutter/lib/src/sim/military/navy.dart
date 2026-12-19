// Port of src/GrandStrategy.Sim/Military/Navy.cs (Fleet state is in sim_model.dart).
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../../map/sea_zones.dart';
import '../simulation.dart';
import '../science/research.dart';

class FleetMission {
  static const int patrol = 1;
  static const int blockade = 2;
  static const int escort = 3;

  static bool isValid(int mission) => mission >= patrol && mission <= escort;

  static String name(int mission) {
    if (mission == blockade) return 'Blockade';
    if (mission == escort) return 'Escort';
    return 'Patrol';
  }
}

class NavySystem {
  static const int shipCost = 8;
  static const int shipsPerBuild = 5;
  static const int strengthPerShip = 2;
  static const int blockadePercentPerFleet = 6;
  static const int maxBlockadePercent = 30;
  static const int escortReliefPercent = 4;

  static Fleet? find(WorldState world, int fleetId) {
    for (int i = 0; i < world.fleets.length; i++) {
      if (world.fleets[i].id == fleetId) return world.fleets[i];
    }
    return null;
  }

  static List<Fleet> of(WorldState world, int nation) {
    final List<Fleet> result = [];
    for (int i = 0; i < world.fleets.length; i++) {
      if (world.fleets[i].nation == nation) result.add(world.fleets[i]);
    }
    return result;
  }

  static bool seaControl(Simulation simulation, int provinceId, int nation) {
    final WorldState world = simulation.world;
    bool mine = false;
    List<int>? water;
    for (int i = 0; i < world.fleets.length; i++) {
      final Fleet fleet = world.fleets[i];
      if (fleet.ships <= 0) continue;
      bool present = fleet.seaZone < 0 && fleet.provinceId == provinceId;
      if (!present && fleet.seaZone >= 0 && provinceId >= 0 && provinceId < simulation.map.provinceCount) {
        // a fleet at sea holds the water its zone covers, which reaches the coast
        final definition = simulation.map.provinces[provinceId];
        water ??= SeaZones.zonesOfPort(definition.centerLon, definition.centerLat);
        present = water.contains(fleet.seaZone);
      }
      if (!present) continue;
      final NationState? other = world.nation(fleet.nation);
      if (fleet.nation == nation) {
        mine = true;
        continue;
      }
      if (other != null && world.nation(nation) != null && world.nation(nation)!.isAtWarWith(fleet.nation)) {
        return false;
      }
    }
    return mine;
  }

  static CommandResult build(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? nation = world.nation(actor);
    if (nation == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    final int provinceId = command.provinceId;
    if (provinceId < 0 || provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (!simulation.map.provinces[provinceId].isCoastal) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (world.provinces[provinceId].controller != actor) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    const int cost = shipCost * shipsPerBuild;
    if (nation.treasury < cost) return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);

    nation.treasury -= cost;
    final Fleet fleet = Fleet()
      ..id = world.nextFleetId++
      ..nation = actor
      ..provinceId = provinceId
      ..ships = shipsPerBuild
      ..strength = shipsPerBuild * strengthPerShip;
    world.fleets.add(fleet);
    world.events.append(SimEvent(world.tick, EventType.fleetBuilt, actor, 0, provinceId, -1, fleet.id, -1,
        Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command, fleet.id);
  }

  static CommandResult move(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final Fleet? fleet = find(world, command.armyId);
    if (fleet == null || fleet.nation != actor) return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    final int target = command.provinceId;
    if (target < 0 || target >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (!simulation.map.provinces[target].isCoastal) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    bool linked = false;
    final int links = simulation.sea.count(fleet.provinceId);
    for (int i = 0; i < links; i++) {
      if (simulation.sea.at(fleet.provinceId, i) == target) {
        linked = true;
        break;
      }
    }
    if (!linked) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    fleet.moveTarget = target;
    fleet.moveProgress = 0;
    return CommandResult(CommandOutcome.accepted, command, fleet.id);
  }

  /// Put to sea: a fleet in port sails into the water its port opens onto, and a
  /// fleet already at sea moves to a zone within reach of the one it is in.
  static CommandResult sail(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final Fleet? fleet = find(world, command.armyId);
    if (fleet == null || fleet.nation != actor) {
      return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    }
    final int zone = command.amount;
    if (zone < 0 || zone >= SeaZones.count) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (fleet.seaZone >= 0) {
      if (!SeaZones.adjacent(fleet.seaZone, zone)) {
        return CommandResult(CommandOutcome.rejectedNotAllowed, command);
      }
    } else {
      final int port = fleet.provinceId;
      if (port < 0 || port >= simulation.map.provinceCount) {
        return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
      }
      final definition = simulation.map.provinces[port];
      if (!definition.isCoastal) {
        return CommandResult(CommandOutcome.rejectedNotAllowed, command);
      }
      if (!SeaZones.zonesOfPort(definition.centerLon, definition.centerLat).contains(zone)) {
        return CommandResult(CommandOutcome.rejectedNotAllowed, command);
      }
    }
    fleet.seaZone = zone;
    fleet.moveTarget = -1;
    fleet.moveProgress = 0;
    world.events.append(SimEvent(world.tick, EventType.armyMoved, actor, 0, fleet.provinceId,
        fleet.id, zone, -1, Visibility.forNation(actor)));
    return CommandResult(CommandOutcome.accepted, command, fleet.id);
  }

  /// Put in at a port: the fleet leaves the water for a coastal province its
  /// zone touches, and only one its nation holds.
  static CommandResult unload(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final Fleet? fleet = find(world, command.armyId);
    if (fleet == null || fleet.nation != actor) {
      return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    }
    if (fleet.seaZone < 0) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    final int target = command.provinceId;
    if (target < 0 || target >= simulation.map.provinceCount) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[target];
    if (province.controller != actor) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    final definition = simulation.map.provinces[target];
    if (!definition.isCoastal) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    if (!SeaZones.zonesOfPort(definition.centerLon, definition.centerLat).contains(fleet.seaZone)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    fleet.provinceId = target;
    fleet.seaZone = -1;
    fleet.moveTarget = -1;
    fleet.moveProgress = 0;
    return CommandResult(CommandOutcome.accepted, command, fleet.id);
  }

  static CommandResult setMission(Simulation simulation, SimCommand command, int actor) {
    final Fleet? fleet = find(simulation.world, command.armyId);
    if (fleet == null || fleet.nation != actor) return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    if (!FleetMission.isValid(command.amount)) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    fleet.mission = command.amount & 0xFF;
    return CommandResult(CommandOutcome.accepted, command, fleet.id);
  }

  static CommandResult disband(Simulation simulation, SimCommand command, int actor) {
    final Fleet? fleet = find(simulation.world, command.armyId);
    if (fleet == null || fleet.nation != actor) return CommandResult(CommandOutcome.rejectedNoSuchArmy, command);
    simulation.world.fleets.remove(fleet);
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void tick(Simulation simulation) {
    final WorldState world = simulation.world;
    if (world.fleets.isEmpty) return;
    final int per = simulation.config.baseMoveTicksPerProvince > 1 ? simulation.config.baseMoveTicksPerProvince : 1;
    final int step = math.max(5, 100 ~/ per);
    for (int i = 0; i < world.fleets.length; i++) {
      final Fleet fleet = world.fleets[i];
      if (fleet.seaZone >= 0 || fleet.moveTarget < 0) continue;
      fleet.moveProgress = math.min(100, fleet.moveProgress + step);
      if (fleet.moveProgress >= 100) {
        fleet.provinceId = fleet.moveTarget;
        fleet.moveTarget = -1;
        fleet.moveProgress = 0;
      }
    }

    for (int i = 0; i < world.fleets.length; i++) {
      final Fleet attacker = world.fleets[i];
      if (attacker.ships <= 0) continue;
      for (int j = 0; j < world.fleets.length; j++) {
        if (i == j) continue;
        final Fleet defender = world.fleets[j];
        if (defender.ships <= 0) continue;
        if (defender.provinceId != attacker.provinceId) continue;
        final NationState? a = world.nation(attacker.nation);
        final NationState? b = world.nation(defender.nation);
        if (a == null || b == null || !a.isAtWarWith(b.id)) continue;
        final double attackerPower = attacker.strength *
            (attacker.mission == FleetMission.patrol ? 1.0 : 0.6) *
            ResearchSystem.navyMultiplier(world, attacker.nation);
        final double defenderPower = defender.strength *
            (defender.mission == FleetMission.patrol ? 1.0 : 0.6) *
            ResearchSystem.navyMultiplier(world, defender.nation);
        final double total = attackerPower + defenderPower;
        if (total <= 0) continue;
        final int attackerLoss = math.max(1, (attacker.ships * (defenderPower / total) * 0.25).round());
        final int defenderLoss = math.max(1, (defender.ships * (attackerPower / total) * 0.25).round());
        attacker.ships = math.max(0, attacker.ships - attackerLoss);
        defender.ships = math.max(0, defender.ships - defenderLoss);
        attacker.strength = attacker.ships * strengthPerShip;
        defender.strength = defender.ships * strengthPerShip;
        world.events.append(SimEvent(world.tick, EventType.navalBattle, attacker.nation, defender.nation,
            attacker.provinceId, -1, attackerLoss + defenderLoss, -1, Visibility.publicAll));
        if (defender.ships <= 0) world.fleets.remove(defender);
        if (attacker.ships <= 0) {
          world.fleets.remove(attacker);
          break;
        }
      }
    }
  }

  static double blockadeMultiplier(WorldState world, int nation) {
    final NationState? target = world.nation(nation);
    if (target == null) return 1.0;
    int blockaders = 0, escorts = 0;
    for (int i = 0; i < world.fleets.length; i++) {
      final Fleet fleet = world.fleets[i];
      if (fleet.ships <= 0) continue;
      if (fleet.nation == nation) {
        if (fleet.mission == FleetMission.escort) escorts++;
        continue;
      }
      if (fleet.mission != FleetMission.blockade) continue;
      if (!target.isAtWarWith(fleet.nation)) continue;
      if (world.provinces[fleet.provinceId].controller != nation) continue;
      blockaders++;
    }
    if (blockaders == 0) return 1.0;
    int percent = blockaders * blockadePercentPerFleet - escorts * escortReliefPercent;
    if (percent < 0) percent = 0;
    if (percent > maxBlockadePercent) percent = maxBlockadePercent;
    return 1.0 - percent / 100.0;
  }

  static List<int> reachable(Simulation simulation, int provinceId) {
    final List<int> result = [];
    final int links = simulation.sea.count(provinceId);
    for (int i = 0; i < links; i++) {
      result.add(simulation.sea.at(provinceId, i));
    }
    return result;
  }
}
