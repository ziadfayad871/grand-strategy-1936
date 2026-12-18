// Port of src/GrandStrategy.Sim/Politics/FactionSystem.cs.
import 'dart:math' as math;

import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class Faction {
  static const int army = 0;
  static const int clergy = 1;
  static const int landowners = 2;
  static const int workers = 3;
}

class FactionSystem {
  static const int count = 4;
  static const int revoltMood = 20;
  static const int revoltInfluence = 55;
  static const int moodDriftPerMonth = 1;

  static String nameArabic(int faction) {
    if (faction == Faction.army) return 'الجيش';
    if (faction == Faction.clergy) return 'رجال الدين';
    if (faction == Faction.landowners) return 'كبار الملاك';
    return 'العمال';
  }

  static String nameEnglish(int faction) {
    if (faction == Faction.army) return 'Army';
    if (faction == Faction.clergy) return 'Clergy';
    if (faction == Faction.landowners) return 'Landowners';
    return 'Workers';
  }

  static void recompute(Simulation simulation, NationState nation) {
    final WorldState world = simulation.world;
    int provinces = 0, population = 0, wealth = 0, faithful = 0, men = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != nation.id) continue;
      provinces++;
      population += province.population;
      wealth += province.wealth;
      final int slot = nation.stateReligion;
      if (slot >= 0 && slot < province.religion.length) {
        faithful += province.population * province.religion[slot] ~/ 100;
      }
    }
    for (int a = 0; a < nation.armyIds.length; a++) {
      final Army? army = world.armyById(nation.armyIds[a]);
      if (army != null) men += army.strength;
    }
    if (provinces == 0) return;

    final int pool = math.max(1, nation.manpower + men);
    nation.factionInfluence[Faction.army] = _clamp(10 + 80 * men ~/ pool, 5, 95);
    nation.factionInfluence[Faction.clergy] =
        _clamp(population > 0 ? 10 + 80 * faithful ~/ population : 30, 5, 95);
    nation.factionInfluence[Faction.landowners] =
        _clamp(10 + 80 * wealth ~/ math.max(1, population ~/ 20), 5, 95);
    nation.factionInfluence[Faction.workers] =
        _clamp(10 + 80 * population ~/ math.max(1, population + wealth * 4), 5, 95);
  }

  static void shift(NationState nation, int faction, int delta) {
    if (delta == 0) return;
    final int next = nation.factionMood[faction] + delta;
    nation.factionMood[faction] = _clamp(next, 0, 100);
  }

  static void tick(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int n = 1; n < world.nations.length; n++) {
      final NationState nation = world.nations[n];
      recompute(simulation, nation);
      for (int f = 0; f < count; f++) {
        int mood = nation.factionMood[f];
        if (mood > 50) {
          mood = math.max(50, mood - moodDriftPerMonth);
        } else if (mood < 50) {
          mood = math.min(50, mood + moodDriftPerMonth);
        }
        nation.factionMood[f] = mood;
        if (mood >= revoltMood || nation.factionInfluence[f] < revoltInfluence) continue;
        nation.stability = math.max(0, nation.stability - 6);
        nation.factionMood[f] = mood + 12;
        int worst = -1;
        for (int i = 0; i < world.provinces.length; i++) {
          if (world.provinces[i].controller != nation.id) continue;
          if (worst < 0 || world.provinces[i].unrest > world.provinces[worst].unrest) worst = i;
        }
        if (worst >= 0) {
          world.provinces[worst].unrest = math.min(100, world.provinces[worst].unrest + 12);
        }
        world.events.append(SimEvent(world.tick, EventType.factionRevolt, nation.id, 0, worst, -1,
            f, -1, Visibility.publicAll));
      }
    }
  }

  static int stabilityDrift(NationState nation) {
    int weighted = 0, weight = 0;
    for (int f = 0; f < count; f++) {
      weighted += (nation.factionMood[f] - 50) * nation.factionInfluence[f];
      weight += nation.factionInfluence[f];
    }
    if (weight == 0) return 0;
    return _roundHalfEven(weighted / weight / 10.0);
  }

  static void onWarDeclared(NationState nation) {
    shift(nation, Faction.army, 12);
    shift(nation, Faction.workers, -8);
    shift(nation, Faction.clergy, 3);
  }

  static void onPeaceMade(NationState nation) {
    shift(nation, Faction.army, -10);
    shift(nation, Faction.workers, 8);
  }

  static void onTaxSet(NationState nation, int rate) {
    if (rate < nation.taxRate && rate > 30) {
      shift(nation, Faction.workers, 3);
      shift(nation, Faction.landowners, 2);
    } else if (rate >= 50) {
      shift(nation, Faction.landowners, -6);
      shift(nation, Faction.workers, -10);
    } else if (rate <= 30) {
      shift(nation, Faction.landowners, 6);
      shift(nation, Faction.workers, 4);
    }
  }

  static void onUnrestSuppressed(NationState nation) {
    shift(nation, Faction.army, 6);
    shift(nation, Faction.workers, -12);
  }

  static void onCivicBuilt(NationState nation) {
    shift(nation, Faction.workers, 5);
    shift(nation, Faction.landowners, -2);
  }

  static int _clamp(int value, int low, int high) {
    return value < low ? low : (value > high ? high : value);
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
