// Port of src/GrandStrategy.Sim/Military/Missiles.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import 'air_force.dart';

class Missiles {
  static const int shortRange = 1;
  static const int longRange = 2;

  static const int shortRangeCost = 80;
  static const int longRangeCost = 200;
  static const int shortRangeHops = 4;
  static const int longRangeHops = 12;

  static const int unrestAdded = 25;
  static const int armyDamage = 3;
  static const int stabilityHit = 2;
  static const int maxInterceptPercent = 70;

  static String nameOf(int kind) =>
      kind == longRange ? 'Long-range missile' : 'Short-range missile';

  static int costOf(int kind) => kind == longRange ? longRangeCost : shortRangeCost;

  static int rangeOf(int kind) => kind == longRange ? longRangeHops : shortRangeHops;

  static bool isValid(int kind) => kind == shortRange || kind == longRange;

  static int count(WorldState world, int nation) {
    final NationState? state = world.nation(nation);
    return state == null ? 0 : state.missilesShort + state.missilesLong;
  }

  static int hopsFromOwnGround(Simulation simulation, int nation, int target, int limit) {
    final WorldState world = simulation.world;
    if (target < 0 || target >= world.provinces.length) return -1;
    final List<int> distance = List<int>.filled(world.provinces.length, -1);
    final List<int> queue = List<int>.filled(world.provinces.length, 0);
    int head = 0, tail = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller != nation) continue;
      distance[i] = 0;
      queue[tail++] = i;
    }
    while (head < tail) {
      final int current = queue[head++];
      if (current == target) return distance[current];
      if (distance[current] >= limit) continue;
      final List<int> neighbours = simulation.map.neighbors(current);
      for (int n = 0; n < neighbours.length; n++) {
        final int next = neighbours[n];
        if (distance[next] != -1) continue;
        distance[next] = distance[current] + 1;
        queue[tail++] = next;
      }
    }
    return distance[target];
  }

  static CommandResult build(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? nation = world.nation(actor);
    if (nation == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    final int kind = math.max(0, math.min(255, command.amount));
    if (!isValid(kind)) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    final int cost = costOf(kind);
    if (nation.treasury < cost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    nation.treasury -= cost;
    if (kind == longRange) {
      nation.missilesLong++;
    } else {
      nation.missilesShort++;
    }
    world.events.append(SimEvent(world.tick, EventType.missileBuilt, actor, actor, -1, -1, kind, -1,
        Visibility.forNation(actor)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult launch(Simulation simulation, SimCommand command, int actor) {
    final WorldState world = simulation.world;
    final NationState? nation = world.nation(actor);
    if (nation == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    final int target = command.provinceId;
    if (target < 0 || target >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[target];
    if (province.controller == actor) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (!nation.isAtWarWith(province.controller)) {
      return CommandResult(CommandOutcome.rejectedNotAtWar, command);
    }

    final int kind = nation.missilesLong > 0
        ? longRange
        : (nation.missilesShort > 0 ? shortRange : 0);
    if (kind == 0) return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    final int hops = hopsFromOwnGround(simulation, actor, target, rangeOf(kind));
    if (hops < 0 || hops > rangeOf(kind)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }

    if (kind == longRange) {
      nation.missilesLong--;
    } else {
      nation.missilesShort--;
    }

    final int defence = _airDefencePercent(simulation, province.controller, target);
    if (defence > 0 && simulation.rng.nextInt(0, 100) < defence) {
      world.events.append(SimEvent(world.tick, EventType.missileIntercepted, actor,
          province.controller, target, -1, kind, -1, Visibility.publicAll));
      return CommandResult(CommandOutcome.accepted, command);
    }

    province.unrest = math.min(100, province.unrest + unrestAdded);
    for (int i = 0; i < world.armies.length; i++) {
      final Army army = world.armies[i];
      if (army.provinceId != target || army.nation != province.controller) continue;
      army.strength = math.max(0, army.strength - armyDamage);
      army.morale = math.max(0, army.morale - 10);
    }
    nation.stability = math.max(0, nation.stability - stabilityHit);
    nation.reputationLoss();
    world.events.append(SimEvent(world.tick, EventType.missileStrike, actor, province.controller,
        target, -1, kind, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static int _airDefencePercent(Simulation simulation, int defender, int target) {
    final WorldState world = simulation.world;
    int planes = 0;
    for (int i = 0; i < world.airWings.length; i++) {
      final AirWing wing = world.airWings[i];
      if (wing.nation != defender || wing.mission != AirMission.superiority || wing.planes <= 0) {
        continue;
      }
      final int hops = hopsFromOwnGround(simulation, defender, target, AirSystem.reachHops);
      if (hops < 0 || hops > AirSystem.reachHops) continue;
      planes += wing.planes;
    }
    if (planes <= 0) return 0;
    return math.min(maxInterceptPercent, planes ~/ 2);
  }
}
