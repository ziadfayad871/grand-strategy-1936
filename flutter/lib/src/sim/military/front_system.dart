// Port of src/GrandStrategy.Sim/Military/FrontSystem.cs.
import 'dart:collection';

import '../commands.dart';
import '../sim_model.dart';
import '../simulation.dart';
import 'movement_system.dart';

class FrontSystem {
  static const int maxTiles = 8;

  static bool isBorder(Simulation sim, int nation, int tile) {
    if (tile < 0 ||
        tile >= sim.world.provinces.length ||
        sim.world.provinces[tile].controller != nation) {
      return false;
    }
    for (final int neighbour in sim.map.neighbors(tile)) {
      final int other = sim.world.provinces[neighbour].controller;
      if (other != 0 && other != nation) return true;
    }
    return false;
  }

  static CommandResult edit(Simulation sim, SimCommand command, NationState nation) {
    final List<int> line = nation.frontTiles;
    if (command.type == CommandType.addFrontTile) {
      final int tile = command.provinceId;
      if (!isBorder(sim, nation.id, tile) ||
          line.length >= maxTiles ||
          line.contains(tile) ||
          (line.isNotEmpty && !sim.map.areAdjacent(line[line.length - 1], tile))) {
        return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
      }
      line.add(tile);
    } else if (command.type == CommandType.activateFront) {
      if (line.isEmpty) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
      for (final int tile in line) {
        if (!isBorder(sim, nation.id, tile)) {
          return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
        }
      }
      nation.frontActive = true;
      _dispatch(sim, nation);
      return CommandResult(CommandOutcome.accepted, command);
    } else {
      line.clear();
    }
    for (final Army army in sim.world.armies) {
      if (army.nation == nation.id) army.frontTile = -1;
    }
    nation.frontActive = false;
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void tick(Simulation sim) {
    for (final NationState nation in sim.world.nations) {
      if (nation.frontActive) _dispatch(sim, nation);
    }
  }

  static int covered(WorldState world, NationState nation) {
    final Set<int> held = {};
    for (final Army army in world.armies) {
      if (army.nation == nation.id &&
          !army.isMoving &&
          nation.frontTiles.contains(army.provinceId) &&
          army.provinceId >= 0 &&
          army.provinceId < world.provinces.length &&
          world.provinces[army.provinceId].controller == nation.id) {
        held.add(army.provinceId);
      }
    }
    return held.length;
  }

  static void _dispatch(Simulation sim, NationState nation) {
    final WorldState world = sim.world;
    final Set<int> used = {};
    final Set<int> reserved = {};
    for (final Army army in world.armies) {
      if (army.nation != nation.id) continue;
      if (army.frontTile >= 0 &&
          (!nation.frontTiles.contains(army.frontTile) ||
              !isBorder(sim, nation.id, army.frontTile) ||
              !reserved.add(army.frontTile))) {
        army.frontTile = -1;
      }
      if (army.frontTile >= 0) used.add(army.id);
    }
    for (final Army army in world.armies) {
      if (army.nation == nation.id &&
          !army.isMoving &&
          army.frontTile < 0 &&
          nation.frontTiles.contains(army.provinceId) &&
          isBorder(sim, nation.id, army.provinceId) &&
          reserved.add(army.provinceId)) {
        army.frontTile = army.provinceId;
        used.add(army.id);
      }
    }
    for (final int tile in nation.frontTiles) {
      if (!isBorder(sim, nation.id, tile)) continue;
      Army? assigned;
      for (final Army a in world.armies) {
        if (a.nation == nation.id && a.frontTile == tile) {
          assigned = a;
          break;
        }
      }
      if (assigned != null && (assigned.isMoving || assigned.provinceId == tile)) continue;
      final List<int> next = List<int>.filled(world.provinces.length, 0);
      final List<int> distance = List<int>.filled(world.provinces.length, -1);
      final Queue<int> queue = Queue<int>();
      distance[tile] = 0;
      queue.add(tile);
      while (queue.isNotEmpty) {
        final int p = queue.removeFirst();
        for (final int n in sim.map.neighbors(p)) {
          if (distance[n] >= 0 || world.provinces[n].controller != nation.id) continue;
          distance[n] = distance[p] + 1;
          next[n] = p;
          queue.add(n);
        }
      }
      final List<Army> available = [];
      for (final Army army in world.armies) {
        if (army.nation != nation.id || army.isMoving) continue;
        final bool eligible =
            assigned == army || (assigned == null && !used.contains(army.id));
        if (!eligible) continue;
        if (army.provinceId < 0 || army.provinceId >= distance.length) continue;
        if (distance[army.provinceId] <= 0) continue;
        if (army.fuel <
            MovementSystem.priceOf(
                army, (sim.config.fuelPerProvince < 1 ? 1 : sim.config.fuelPerProvince))) {
          continue;
        }
        available.add(army);
      }
      available.sort((Army a, Army b) {
        final int cmp = distance[a.provinceId].compareTo(distance[b.provinceId]);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
      for (final Army army in available) {
        final CommandResult result = sim.apply(SimCommand(CommandType.moveArmy, nation.id,
            world.tick,
            provinceId: next[army.provinceId], armyId: army.id));
        if (!result.accepted) continue;
        army.frontTile = tile;
        used.add(army.id);
        break;
      }
    }
  }
}
