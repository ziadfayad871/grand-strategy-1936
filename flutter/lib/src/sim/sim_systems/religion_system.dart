// Port of src/GrandStrategy.Sim/Simulation/ReligionSystem.cs.
import 'dart:math' as math;

import '../sim_model.dart';
import '../simulation.dart';

class ReligionSystem {
  static int dominant(ProvinceState? province) {
    if (province == null) return -1;
    int best = -1;
    int bestShare = 0;
    for (int slot = 0; slot < province.religion.length; slot++) {
      if (province.religion[slot] > bestShare) {
        bestShare = province.religion[slot];
        best = slot;
      }
    }
    return bestShare > 0 ? best : -1;
  }

  static int total(ProvinceState? province) {
    if (province == null) return 0;
    int total = 0;
    for (int slot = 0; slot < province.religion.length; slot++) {
      total += province.religion[slot];
    }
    return total;
  }

  static int pressure(ProvinceState province, int stateReligion) {
    final int dominantSlot = dominant(province);
    if (dominantSlot < 0 || dominantSlot == stateReligion) return 0;
    final int count = total(province);
    if (count <= 0) return 0;
    final int share = (province.religion[dominantSlot] * 100) ~/ count;
    return share >= 60 ? 2 : 1;
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      final NationState? ruler = world.nation(province.controller);
      if (ruler == null || ruler.isDefeated) continue;
      final int p = pressure(province, ruler.stateReligion);
      if (p <= 0) continue;
      province.unrest = math.min(100, province.unrest + p);
    }
  }
}
