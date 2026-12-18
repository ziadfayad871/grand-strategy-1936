// Port of src/GrandStrategy.Sim/World/Nuclear.cs.
import '../economy/buildings.dart';
import '../sim_model.dart';

class Nuclear {
  static const int requiredFactories = 3;
  static const int fundCost = 60;
  static const int progressPerFunding = 8;
  static const int readyAt = 100;

  static const String nameArabic = 'Nuclear program';
  static const String effectArabic =
      "One warhead wipes the province's buildings and halves its population";

  static int factoriesHeld(WorldState world, int nation) {
    int count = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      if (province.controller != nation) continue;
      if (province.building == BuildingKind.civilianFactory) count++;
    }
    return count;
  }

  static (bool, String) prerequisiteMet(WorldState world, NationState? nation) {
    if (nation == null) return (false, 'no nation');
    if (nation.hasWarhead) return (false, 'you already have a warhead');
    if (nation.nuclearProgress >= readyAt) {
      return (false, 'the program is done and waiting for the strike');
    }
    final int factories = factoriesHeld(world, nation.id);
    if (factories < requiredFactories) {
      return (
        false,
        'needs $requiredFactories provinces with a civilian factory, you have $factories'
      );
    }
    return (true, '');
  }
}
