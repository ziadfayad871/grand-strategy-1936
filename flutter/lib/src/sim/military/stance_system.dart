// Port of src/GrandStrategy.Sim/Military/StanceSystem.cs.
import '../sim_model.dart';

class StanceSystem {
  static double powerMultiplier(int stance, bool defending) {
    if (stance == ArmyStance.defensive) return defending ? 1.15 : 0.90;
    if (stance == ArmyStance.aggressive) return defending ? 0.95 : 1.15;
    if (stance == ArmyStance.foraging) return 0.90;
    if (stance == ArmyStance.retreating) return 0.80;
    return 1.0;
  }

  static bool refuelsAnywhere(int stance) => stance == ArmyStance.foraging;

  static String nameArabic(int stance) {
    if (stance == ArmyStance.defensive) return 'دفاعي';
    if (stance == ArmyStance.aggressive) return 'هجومي';
    if (stance == ArmyStance.foraging) return 'تمشيط';
    return 'انسحاب';
  }
}
