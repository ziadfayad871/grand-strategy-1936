// Port of src/GrandStrategy.Sim/Simulation/SituationSystem.cs.
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class SituationKind {
  static const int armyFarFromHome = 1;
  static const int provinceStarving = 2;
  static const int allyCollapsing = 3;
  static const int capitalThreatened = 4;
  static const int treasuryEmpty = 5;
  static const int enemyWeakening = 6;
}

class SituationSystem {
  static void check(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated) continue;

      final int capital = nation.capitalProvince;
      if (capital >= 0 && capital < world.provinces.length) {
        final int neighbourCount = simulation.map.neighborCount(capital);
        for (int k = 0; k < neighbourCount; k++) {
          final int next = simulation.map.neighborAt(capital, k);
          if (world.provinces[next].controller == nation.id) continue;
          if (!nation.isAtWarWith(world.provinces[next].controller)) continue;
          if (world.armiesIn(next).isEmpty) continue;
          _raise(world, nation.id, SituationKind.capitalThreatened, capital, world.provinces[next].controller);
          break;
        }
      }

      if (nation.treasury == 0) _raise(world, nation.id, SituationKind.treasuryEmpty, -1, 0);

      for (int a = 0; a < world.armies.length; a++) {
        final Army army = world.armies[a];
        if (army.nation != nation.id) continue;
        if (army.supply > 0) continue;
        _raise(world, nation.id, SituationKind.armyFarFromHome, army.provinceId, army.id);
      }

      for (int allyIndex = 0; allyIndex < nation.allies.length; allyIndex++) {
        final NationState? ally = world.nation(nation.allies[allyIndex]);
        if (ally == null) continue;
        if (ally.warExhaustion >= 80 || ally.isDefeated) {
          _raise(world, nation.id, SituationKind.allyCollapsing, -1, ally.id);
        }
      }
    }
  }

  static void _raise(WorldState world, int nation, int kind, int provinceId, int subject) {
    int lookback = 0;
    for (int i = world.events.count - 1; i >= 0 && lookback < 200; i--, lookback++) {
      final SimEvent evt = world.events[i];
      if (evt.type != EventType.situationRaised) continue;
      if (evt.actor != nation) continue;
      if (evt.value != kind) continue;
      if (evt.provinceId != provinceId) continue;
      if (evt.armyId != subject) continue;
      return;
    }
    world.events.append(SimEvent(world.tick, EventType.situationRaised, nation, 0, provinceId, subject, kind, -1,
        Visibility.forNation(nation)));
  }
}
