// Port of src/GrandStrategy.Sim/Simulation/PoliticsSystem.cs.
import 'dart:math' as math;

import '../diplomacy/subjugation.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/government.dart';

class PoliticsSystem {
  static void tick(Simulation simulation) {
    final WorldState world = simulation.world;
    if (world.tick % 24 != 0) return;

    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated) continue;

      Subjugation.decayGrievances(world);
      int drift = Governments.stabilityPerMonth(nation.government);
      if (nation.ministers[2].competence >= 65) drift += 1;
      if (drift != 0) {
        nation.stability = math.max(0, math.min(100, nation.stability + drift));
      }

      if (nation.atWarWith.isNotEmpty) {
        final int before = nation.warExhaustion;
        nation.warExhaustion = math.min(100, nation.warExhaustion + 1);
        if (before < 50 && nation.warExhaustion >= 50) {
          world.events.append(SimEvent(world.tick, EventType.warExhaustionMilestone, nation.id, 0,
              -1, -1, 50, -1, Visibility.forNation(nation.id)));
        }
        if (nation.warExhaustion >= 70 && simulation.rng.nextDouble() < 0.02) {
          nation.stability = math.max(0, nation.stability - 8);
          world.events.append(SimEvent(world.tick, EventType.strike, nation.id, 0, -1, -1,
              nation.warExhaustion, -1, Visibility.publicAll));
        }
      } else if (nation.warExhaustion > 0 && world.tick % 168 == 0) {
        nation.warExhaustion--;
      }

      if (nation.warExhaustion >= 90 &&
          nation.stability <= 20 &&
          simulation.rng.nextDouble() < 0.05) {
        nation.stability = math.min(100, nation.stability + 25);
        nation.warExhaustion = math.max(0, nation.warExhaustion - 30);
        world.events.append(SimEvent(world.tick, EventType.coup, nation.id, nation.id, -1, -1,
            nation.stability, -1, Visibility.publicAll));
      }

      for (int g = 0; g < world.generals.length; g++) {
        final General general = world.generals[g];
        if (general.nation != nation.id) continue;
        if (nation.warExhaustion > 60 && simulation.rng.nextDouble() < 0.01) {
          general.loyalty = math.max(0, general.loyalty - 3);
        }
        if (general.loyalty < 25 && !general.refused && simulation.rng.nextDouble() < 0.02) {
          general.refused = true;
          world.events.append(SimEvent(world.tick, EventType.generalRefused, nation.id, 0, -1, -1,
              general.id, -1, Visibility.forNation(nation.id)));
        }
      }
    }
  }
}
