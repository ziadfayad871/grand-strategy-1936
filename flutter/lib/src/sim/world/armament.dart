// Port of src/GrandStrategy.Sim/World/Armament.cs.
import '../economy/buildings.dart';
import '../sim_model.dart';

class Armament {
  static const int tankCost = 45;
  static const int planeCost = 90;
  static const int maxTanks = 40;
  static const int maxPlanes = 20;

  static bool hasMilitaryIndustry(WorldState world, int nation) {
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != nation) continue;
      if (province.building == BuildingKind.militaryIndustry) return true;
    }
    return false;
  }

  static String explain(bool tanks) {
    return tanks
        ? 'One tank: +2% army strength, needs a military factory'
        : 'One plane: +5% army strength, needs a military factory';
  }
}
