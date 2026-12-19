// Province decrees and the multi-month recruit queue.
//
// Everything here is driven from the province card the player opens on the
// map: a decree that costs money and moves unrest, and a recruit order that
// trains troops over several months instead of producing them instantly.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class ProvinceOrders {
  static const int festivalUnrest = 15;
  static const int assimilateUnrest = 8;
  static const int plunderUnrest = 20;
  static const int genocideUnrest = 40;
  static const int genocideShare = 70; // percent of the population left
  static const int recruitTurns = 4;
  static const int maxSupplyLevel = 5;

  // ---------------------------------------------------------------- cores

  /// A province is a core of [nation] when the nation claims it, or when it
  /// holds it and nobody has claimed it away.
  static bool isCore(ProvinceState province, int nation) {
    if (province.claimedBy == nation) return true;
    return province.claimedBy == 255 && province.owner == nation;
  }

  static int coresOf(WorldState world, int nation) {
    int count = 0;
    for (final ProvinceState province in world.provinces) {
      if (isCore(province, nation)) count++;
    }
    return count;
  }

  // ---------------------------------------------------------------- costs

  static int festivalCost(ProvinceState province) => 40 + province.population ~/ 20000;

  static int assimilateCost(ProvinceState province) => 90 + province.population ~/ 40000;

  static int investCost(ProvinceState province) => 60 + province.population ~/ 25000;

  static int recruitCost(Simulation simulation, int troops) =>
      Simulation.recruitQuote(simulation.config, troops).$1;

  static int recruitManpower(Simulation simulation, int troops) =>
      Simulation.recruitQuote(simulation.config, troops).$2;

  // ---------------------------------------------------------------- checks

  static ProvinceState? _provinceOf(Simulation simulation, SimCommand command) {
    final int id = command.provinceId;
    if (id < 0 || id >= simulation.world.provinces.length) return null;
    return simulation.world.provinces[id];
  }

  static CommandResult _reject(SimCommand command, int outcome) =>
      CommandResult(outcome, command);

  static bool _mine(ProvinceState province, NationState actor) =>
      province.controller == actor.id;

  static bool _occupied(ProvinceState province, NationState actor) =>
      province.controller == actor.id && province.owner != actor.id;

  // ---------------------------------------------------------------- decrees

  static CommandResult festival(Simulation simulation, SimCommand command, NationState actor) {
    final ProvinceState? province = _provinceOf(simulation, command);
    if (province == null) return _reject(command, CommandOutcome.rejectedInvalidTarget);
    if (!_mine(province, actor)) return _reject(command, CommandOutcome.rejectedNotAllowed);
    final int cost = festivalCost(province);
    if (actor.treasury < cost) return _reject(command, CommandOutcome.rejectedInsufficientFunds);
    actor.treasury -= cost;
    province.unrest = math.max(0, province.unrest - festivalUnrest);
    simulation.world.events.append(SimEvent(simulation.world.tick, EventType.unrestSuppressed,
        actor.id, 0, province.id, -1, -festivalUnrest, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult assimilate(Simulation simulation, SimCommand command, NationState actor) {
    final ProvinceState? province = _provinceOf(simulation, command);
    if (province == null) return _reject(command, CommandOutcome.rejectedInvalidTarget);
    if (!_mine(province, actor)) return _reject(command, CommandOutcome.rejectedNotAllowed);
    if (province.claimedBy == actor.id) return _reject(command, CommandOutcome.rejectedNotAllowed);
    final int cost = assimilateCost(province);
    if (actor.treasury < cost) return _reject(command, CommandOutcome.rejectedInsufficientFunds);
    actor.treasury -= cost;
    province.claimedBy = actor.id;
    province.claimedSince = simulation.world.tick;
    province.unrest = math.min(100, province.unrest + assimilateUnrest);
    simulation.world.events.append(SimEvent(simulation.world.tick, EventType.nationClaimed,
        actor.id, province.owner, province.id, -1, 0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult invest(Simulation simulation, SimCommand command, NationState actor,
      {required bool infrastructure}) {
    final ProvinceState? province = _provinceOf(simulation, command);
    if (province == null) return _reject(command, CommandOutcome.rejectedInvalidTarget);
    if (!_mine(province, actor)) return _reject(command, CommandOutcome.rejectedNotAllowed);
    final int cost = investCost(province);
    if (actor.treasury < cost) return _reject(command, CommandOutcome.rejectedInsufficientFunds);
    if (infrastructure && province.supplyLevel >= maxSupplyLevel) {
      return _reject(command, CommandOutcome.rejectedNotAllowed);
    }
    actor.treasury -= cost;
    if (infrastructure) {
      province.supplyLevel += 1;
    } else {
      province.wealth += 15 + province.population ~/ 5000;
    }
    simulation.world.events.append(SimEvent(simulation.world.tick, EventType.buildingCompleted,
        actor.id, 0, province.id, -1, infrastructure ? 1 : 0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult plunder(Simulation simulation, SimCommand command, NationState actor) {
    final ProvinceState? province = _provinceOf(simulation, command);
    if (province == null) return _reject(command, CommandOutcome.rejectedInvalidTarget);
    if (!_occupied(province, actor)) return _reject(command, CommandOutcome.rejectedNotAllowed);
    final int loot = province.wealth ~/ 3;
    if (loot < 1) return _reject(command, CommandOutcome.rejectedNotAllowed);
    province.wealth -= loot;
    actor.treasury += loot;
    province.unrest = math.min(100, province.unrest + plunderUnrest);
    actor.reputationLoss();
    simulation.world.events.append(SimEvent(simulation.world.tick, EventType.tributePaid,
        actor.id, province.owner, province.id, -1, loot, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult genocide(Simulation simulation, SimCommand command, NationState actor) {
    final ProvinceState? province = _provinceOf(simulation, command);
    if (province == null) return _reject(command, CommandOutcome.rejectedInvalidTarget);
    if (!_occupied(province, actor)) return _reject(command, CommandOutcome.rejectedNotAllowed);
    if (province.population < 1000) return _reject(command, CommandOutcome.rejectedNotAllowed);
    province.population = province.population * genocideShare ~/ 100;
    province.unrest = math.min(100, province.unrest + genocideUnrest);
    actor.reputationLoss();
    actor.reputationLoss();
    for (final NationState other in simulation.world.nations) {
      if (other.id == actor.id) continue;
      other.grievances[actor.id] = math.min(255, other.grievances[actor.id] + 12);
    }
    simulation.world.events.append(SimEvent(simulation.world.tick, EventType.riot, actor.id,
        province.owner, province.id, -1, province.population, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult abandon(Simulation simulation, SimCommand command, NationState actor) {
    final ProvinceState? province = _provinceOf(simulation, command);
    if (province == null) return _reject(command, CommandOutcome.rejectedInvalidTarget);
    if (province.owner != actor.id || province.controller != actor.id) {
      return _reject(command, CommandOutcome.rejectedNotAllowed);
    }
    if (province.isCapital || province.id == actor.capitalProvince) {
      return _reject(command, CommandOutcome.rejectedNotAllowed);
    }
    province.owner = 0;
    province.controller = 0;
    province.claimedBy = 255;
    province.unrest = 0;
    province.resistance = 0;
    simulation.world.events.append(SimEvent(simulation.world.tick, EventType.provinceLiberated,
        actor.id, 0, province.id, -1, 0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  // ------------------------------------------------------- recruit queue

  static CommandResult enqueueRecruit(
      Simulation simulation, SimCommand command, NationState actor) {
    final ProvinceState? province = _provinceOf(simulation, command);
    if (province == null) return _reject(command, CommandOutcome.rejectedInvalidTarget);
    if (!_mine(province, actor)) return _reject(command, CommandOutcome.rejectedNotAllowed);
    final WorldState world = simulation.world;
    for (final RecruitOrder existing in world.recruitOrders) {
      if (existing.provinceId == province.id && existing.nation == actor.id) {
        return _reject(command, CommandOutcome.rejectedNotAllowed);
      }
    }
    int troops = command.amount > 0 ? command.amount : simulation.config.startingArmyStrength;
    troops = math.max(1, math.min(troops, simulation.config.maxRecruitPerOrder));
    final int cost = recruitCost(simulation, troops);
    final int manpower = recruitManpower(simulation, troops);
    if (actor.treasury < cost || actor.manpower < manpower) {
      return _reject(command, CommandOutcome.rejectedInsufficientFunds);
    }
    actor.treasury -= cost;
    actor.manpower -= manpower;
    world.recruitOrders.add(RecruitOrder()
      ..provinceId = province.id
      ..nation = actor.id
      ..target = troops
      ..ready = 0
      ..perTurn = math.max(1, (troops + recruitTurns - 1) ~/ recruitTurns)
      ..moveTo = command.textId > 0 ? command.textId - 1 : -1
      ..startedTick = world.tick);
    world.events.append(SimEvent(world.tick, EventType.buildingStarted, actor.id, 0, province.id,
        -1, troops, -1, Visibility.forNation(actor.id)));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult cancelRecruit(
      Simulation simulation, SimCommand command, NationState actor) {
    final ProvinceState? province = _provinceOf(simulation, command);
    if (province == null) return _reject(command, CommandOutcome.rejectedInvalidTarget);
    final WorldState world = simulation.world;
    for (int i = 0; i < world.recruitOrders.length; i++) {
      final RecruitOrder order = world.recruitOrders[i];
      if (order.provinceId != province.id || order.nation != actor.id) continue;
      actor.treasury += recruitCost(simulation, order.target) ~/ 2;
      world.recruitOrders.removeAt(i);
      return CommandResult(CommandOutcome.accepted, command);
    }
    return _reject(command, CommandOutcome.rejectedNotAllowed);
  }

  /// What the province card shows: the order training in this province, or null.
  static RecruitOrder? orderAt(WorldState world, int provinceId, int nation) {
    for (final RecruitOrder order in world.recruitOrders) {
      if (order.provinceId == provinceId && order.nation == nation) return order;
    }
    return null;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    if (world.recruitOrders.isEmpty) return;
    final List<RecruitOrder> done = <RecruitOrder>[];
    for (final RecruitOrder order in world.recruitOrders) {
      final ProvinceState province = world.provinces[order.provinceId];
      if (province.controller != order.nation) {
        done.add(order);
        continue;
      }
      order.ready = math.min(order.target, order.ready + order.perTurn);
      if (order.ready < order.target) continue;
      final NationState? nation = world.nation(order.nation);
      if (nation == null) {
        done.add(order);
        continue;
      }
      final Army army = Army()
        ..id = world.nextArmyId++
        ..nation = nation.id
        ..provinceId = province.id
        ..strength = order.target
        ..morale = 70
        ..supply = province.supplyLevel
        ..stance = ArmyStance.defensive
        ..moveTarget = -1
        ..generalId = -1
        ..fuel = Army.fuelCapacity
        ..createdTick = world.tick;
      if (order.moveTo >= 0 && order.moveTo < world.provinces.length) {
        army.moveTarget = order.moveTo;
        army.moveProgress = 0;
      }
      world.armies.add(army);
      nation.armyIds.add(army.id);
      world.events.append(SimEvent(world.tick, EventType.armyRecruited, nation.id, 0, province.id,
          army.id, order.target, -1, Visibility.publicAll));
      done.add(order);
    }
    for (final RecruitOrder order in done) {
      world.recruitOrders.remove(order);
    }
  }
}
