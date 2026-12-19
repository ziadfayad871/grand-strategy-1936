// Port of src/GrandStrategy.Sim/Military/MovementSystem.cs.
import 'dart:math' as math;

import '../../map/province_definition.dart';
import '../commands.dart';
import '../economy/buildings.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import 'stance_system.dart';
import 'sea_routes.dart';

class MovementSystem {
  static int priceOf(Army army, int fuelPerProvince) {
    return army.fastPace ? fuelPerProvince * 2 : fuelPerProvince;
  }

  static CommandResult stop(Simulation simulation, SimCommand command, int actor) {
    final Army? army = simulation.world.armyById(command.armyId);
    if (army == null) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (army.nation != actor) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    army.moveTarget = -1;
    army.moveProgress = 0;
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult setPace(Simulation simulation, SimCommand command, int actor) {
    final Army? army = simulation.world.armyById(command.armyId);
    if (army == null) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (army.nation != actor) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    army.fastPace = command.amount != 0;
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult setRoads(Simulation simulation, SimCommand command, int actor) {
    final Army? army = simulation.world.armyById(command.armyId);
    if (army == null) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (army.nation != actor) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    army.useRoads = command.amount != 0;
    return CommandResult(CommandOutcome.accepted, command);
  }

  static bool canReach(Simulation simulation, int from, int to) {
    if (from == to) return false;
    if (simulation.map.areAdjacent(from, to)) return true;
    final SeaRoutes sea = simulation.sea;
    final int links = sea.count(from);
    for (int i = 0; i < links; i++) {
      if (sea.at(from, i) == to) return true;
    }
    return false;
  }

  static bool mayEnter(WorldState world, int actor, int target) {
    final NationState? nation = world.nation(actor);
    if (nation == null || target < 0 || target >= world.provinces.length) return false;
    final int controller = world.provinces[target].controller;
    return controller == actor || nation.isAtWarWith(controller);
  }

  static void tick(Simulation simulation) {
    final WorldState world = simulation.world;
    final int step = math.max(1, 100 ~/ math.max(1, simulation.config.baseMoveTicksPerProvince));
    final int fuelPerProvince = math.max(1, simulation.config.fuelPerProvince);
    for (int i = 0; i < world.armies.length; i++) {
      final Army army = world.armies[i];
      if (!army.isMoving) {
        final ProvinceState? here =
            army.provinceId >= 0 && army.provinceId < world.provinces.length
                ? world.provinces[army.provinceId]
                : null;
        final bool ownGround = here != null && here.controller == army.nation;
        if (ownGround || StanceSystem.refuelsAnywhere(army.stance)) {
          if (army.fuel < Army.fuelCapacity) {
            army.fuel = math.min(
                Army.fuelCapacity, army.fuel + math.max(0, simulation.config.fuelRefillPerTick));
          }
        }
        continue;
      }
      if (!mayEnter(world, army.nation, army.moveTarget) ||
          army.fuel < priceOf(army, fuelPerProvince)) {
        army.moveTarget = -1;
        army.moveProgress = 0;
        continue;
      }
      final int targetProvince = army.moveTarget;
      final double bonus = army.useRoads &&
              targetProvince >= 0 &&
              targetProvince < world.provinces.length
          ? Buildings.movementBonus(world.provinces[targetProvince].building)
          : 0;
      int speed = bonus <= 0 ? step : math.max(1, _roundHalfEven(step * (1.0 + bonus)));
      if (army.fastPace) speed = math.max(1, speed * 2);
      army.moveProgress = math.min(100, army.moveProgress + speed);
      if (army.moveProgress < 100) continue;

      final int target = army.moveTarget;
      army.moveTarget = -1;
      army.moveProgress = 0;
      army.provinceId = target;
      army.fuel = math.max(0, army.fuel - priceOf(army, fuelPerProvince));
      final ProvinceState province = world.provinces[target];
      army.supply = province.supplyLevel;
      world.events.append(SimEvent(world.tick, EventType.armyMoved, army.nation, 0, target,
          army.id, army.strength, -1, Visibility.publicAll));
    }
  }

  static (double, double)? positionOf(Simulation simulation, Army army) {
    final int here = army.provinceId;
    if (here < 0 || here >= simulation.map.provinces.length) return null;
    final ProvinceDefinition from = simulation.map.provinces[here];
    double lon = from.centerLon;
    double lat = from.centerLat;
    final int target = army.moveTarget;
    if (target < 0 || target >= simulation.map.provinces.length) return (lon, lat);
    final ProvinceDefinition to = simulation.map.provinces[target];
    double t = army.moveProgress / 100.0;
    if (t <= 0) return (lon, lat);
    if (t > 1) t = 1;
    lon = from.centerLon + (to.centerLon - from.centerLon) * t;
    lat = from.centerLat + (to.centerLat - from.centerLat) * t;
    return (lon, lat);
  }

  // One search at a time, so the two arrays are kept between calls instead of
  // being filled with -2 for every province of the world on each search. A
  // generation stamp says which provinces this search has already reached, which
  // is the same information the fresh arrays carried.
  static List<int> _previous = <int>[];
  static List<int> _queue = <int>[];
  static List<int> _stamp = <int>[];
  static int _generation = 0;

  static int nextHopToward(Simulation simulation, int nation, int from, int target, int maxNodes) {
    if (from == target) return -1;
    final WorldState world = simulation.world;
    final int count = world.provinces.length;
    if (_previous.length != count) {
      _previous = List<int>.filled(count, -1);
      _queue = List<int>.filled(count, 0);
      _stamp = List<int>.filled(count, 0);
      _generation = 0;
    }
    _generation++;
    final List<int> previous = _previous;
    final List<int> queue = _queue;
    final List<int> stamp = _stamp;
    final int generation = _generation;
    int head = 0, tail = 0;
    queue[tail++] = from;
    previous[from] = -1;
    stamp[from] = generation;
    int visited = 0;
    bool found = false;
    while (head < tail && visited < maxNodes) {
      final int current = queue[head++];
      visited++;
      if (current == target) {
        found = true;
        break;
      }
      final List<int> neighbours = simulation.map.neighbors(current);
      for (int i = 0; i < neighbours.length; i++) {
        final int next = neighbours[i];
        if (stamp[next] == generation) continue;
        final ProvinceState province = world.provinces[next];
        final bool passable = next == target ||
            province.controller == nation ||
            !world.nations[nation].isAtWarWith(province.controller);
        if (!passable) continue;
        previous[next] = current;
        stamp[next] = generation;
        queue[tail++] = next;
      }
    }
    if (!found) return -1;
    int node = target;
    while (previous[node] != from && previous[node] >= 0) {
      node = previous[node];
    }
    return node;
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
