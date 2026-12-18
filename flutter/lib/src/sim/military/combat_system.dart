// Port of src/GrandStrategy.Sim/Military/CombatSystem.cs.
import 'dart:math' as math;

import '../diplomacy/claims.dart';
import '../science/research.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/base_system.dart';
import 'air_force.dart';
import 'stance_system.dart';

class CombatSystem {
  static final List<Army> _buffer = [];
  static final List<int> _busyProvinces = [];

  static void tick(Simulation simulation) {
    final WorldState world = simulation.world;
    _busyProvinces.clear();
    for (int a = 0; a < world.armies.length; a++) {
      final int id = world.armies[a].provinceId;
      if (id < 0 || id >= world.provinces.length) continue;
      if (!_busyProvinces.contains(id)) _busyProvinces.add(id);
    }
    _busyProvinces.sort();
    for (int b = 0; b < _busyProvinces.length; b++) {
      final int provinceId = _busyProvinces[b];
      _buffer.clear();
      for (int a = 0; a < world.armies.length; a++) {
        if (world.armies[a].provinceId == provinceId) _buffer.add(world.armies[a]);
      }
      if (_buffer.length == 1) {
        _tryUnopposedOccupation(simulation, provinceId, _buffer[0]);
        continue;
      }
      _resolveProvince(simulation, provinceId, _buffer);
    }
    _removeDestroyedArmies(world);
  }

  static void _tryUnopposedOccupation(Simulation simulation, int provinceId, Army army) {
    final WorldState world = simulation.world;
    final ProvinceState province = world.provinces[provinceId];
    if (province.controller == army.nation) return;
    final NationState? attackerNation = world.nation(army.nation);
    if (attackerNation == null || !attackerNation.isAtWarWith(province.controller)) return;

    if (world.tick % simulation.config.resistanceIntervalTicks != 0) return;

    final double resistance =
        (province.population / 200.0 + province.fortification * 2.0) / 10.0 + 1.0;
    final double power = estimatePower(simulation, army, province, false);
    final double roll = resistance * (0.85 + simulation.rng.nextDouble() * 0.30);

    final int resistanceLosses = math.max(1, _roundHalfEven(resistance / 8.0));
    world.events.append(SimEvent(world.tick, EventType.battleFought, army.nation,
        province.controller, provinceId, army.id, resistanceLosses, -1, Visibility.publicAll));

    if (power < roll) {
      final int losses = math.max(1, _roundHalfEven(army.strength * 0.08));
      army.strength -= losses;
      army.morale = math.max(0, army.morale - 6);
      return;
    }

    final int cost = math.max(1, _roundHalfEven(army.strength * 0.03));
    army.strength -= cost;
    army.morale = math.max(0, army.morale - 2);
    occupy(simulation, province, army.nation, province.controller);
  }

  static void _resolveProvince(Simulation simulation, int provinceId, List<Army> armies) {
    final WorldState world = simulation.world;
    final ProvinceState province = world.provinces[provinceId];

    Army? defender;
    for (int i = 0; i < armies.length; i++) {
      if (armies[i].nation == province.controller) {
        defender = armies[i];
        break;
      }
    }
    defender ??= armies[0];

    Army? attacker;
    for (int i = 0; i < armies.length; i++) {
      final Army candidate = armies[i];
      if (candidate.nation == defender.nation) continue;
      if (!world.nations[defender.nation].isAtWarWith(candidate.nation)) continue;
      attacker = candidate;
      break;
    }
    if (attacker == null) return;

    final double attackerPower = estimatePower(simulation, attacker, province, false);
    final double defenderPower = estimatePower(simulation, defender, province, true);
    final double attackerRoll = attackerPower * (0.85 + simulation.rng.nextDouble() * 0.30);
    final double defenderRoll = defenderPower * (0.85 + simulation.rng.nextDouble() * 0.30);
    final bool attackerWins = attackerRoll > defenderRoll;

    final Army winner = attackerWins ? attacker : defender;
    final Army loser = attackerWins ? defender : attacker;
    final int casualties = math.max(
        1, _roundHalfEven(loser.strength * (simulation.config.combatAttritionPercent / 100.0)));
    loser.strength -= casualties;
    loser.morale = math.max(0, loser.morale - 12);
    winner.morale = math.max(0, winner.morale - 4);
    winner.experience++;
    loser.experience++;

    world.events.append(SimEvent(world.tick, EventType.battleFought, attacker.nation,
        defender.nation, provinceId, loser.id, casualties, -1, Visibility.publicAll));

    if (attackerWins &&
        attackerPower * 100 >=
            defenderPower * simulation.config.occupationStrengthRatioPercent) {
      occupy(simulation, province, attacker.nation, defender.nation);
    }
  }

  static double supplyFactor(int supply) {
    if (supply < 0) supply = 0;
    if (supply > 100) supply = 100;
    return 0.45 + 0.55 * (supply / 100.0);
  }

  static double estimatePower(
      Simulation simulation, Army army, ProvinceState province, bool defending) {
    final double morale = army.morale / 100.0;
    final double supply = supplyFactor(army.supply);
    double power = army.strength * morale * supply * army.equipmentMultiplier;
    power *= StanceSystem.powerMultiplier(army.stance, defending);
    power *= BaseSystem.airSupportMultiplier(simulation, army.nation, army.provinceId);
    power *= AirSystem.combatMultiplier(simulation, army.nation, army.provinceId);
    power *= ResearchSystem.armyMultiplier(simulation.world, army.nation);
    if (defending) {
      power *= simulation.config.combatDefenderBonus;
      power *= 1.0 + province.fortification * simulation.config.fortificationBonus;
    } else {
      power *= simulation.config.combatAttackerBonus;
    }
    if (army.generalId >= 0) {
      for (int i = 0; i < simulation.world.generals.length; i++) {
        final General general = simulation.world.generals[i];
        if (general.id != army.generalId) continue;
        power *= 1.0 + general.skill / 250.0;
        break;
      }
    }
    return power;
  }

  static void occupy(
      Simulation simulation, ProvinceState province, int newController, int oldController) {
    final WorldState world = simulation.world;
    province.occupiedFrom = province.controller;
    province.controller = newController;
    province.occupiedSince = world.tick;
    province.unrest = math.min(
        100, province.unrest + Claims.occupationUnrestFor(province, newController));
    province.memory.add(ProvinceMemoryEntry(
        world.tick, ProvinceMemoryKind.occupied, newController, oldController, province.id));

    world.events.append(SimEvent(world.tick, EventType.provinceOccupied, newController,
        oldController, province.id, -1, province.population, -1, Visibility.publicAll));

    final NationState? conqueror = world.nation(newController);
    if (conqueror != null) conqueror.provincesTaken++;

    if (province.isCapital && province.owner == oldController) {
      world.events.append(SimEvent(world.tick, EventType.nationDefeated, newController,
          oldController, province.id, -1, 0, -1, Visibility.publicAll));
    }
  }

  static void _removeDestroyedArmies(WorldState world) {
    for (int i = world.armies.length - 1; i >= 0; i--) {
      final Army army = world.armies[i];
      if (army.strength > 0) continue;
      world.armies.removeAt(i);
      final NationState? nation = world.nation(army.nation);
      if (nation != null) nation.armyIds.remove(army.id);
      world.events.append(SimEvent(world.tick, EventType.armyDisbanded, army.nation, 0,
          army.provinceId, army.id, 0, -1, Visibility.publicAll));
    }
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
