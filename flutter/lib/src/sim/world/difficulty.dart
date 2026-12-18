// Port of src/GrandStrategy.Sim/World/Difficulty.cs.
import '../sim_model.dart';

class Difficulty {
  static const int easy = 0;
  static const int normal = 1;
  static const int hard = 2;
  static const int count = 3;

  static bool isValid(int level) => level < count;

  static double playerIncome(int level) {
    if (level == easy) return 1.25;
    if (level == hard) return 0.80;
    return 1.0;
  }

  static double aiIncome(int level) {
    if (level == easy) return 0.85;
    if (level == hard) return 1.20;
    return 1.0;
  }

  static double aiAggression(int level) {
    if (level == easy) return 1.25;
    if (level == hard) return 0.75;
    return 1.0;
  }

  static double playerManpower(int level) {
    if (level == easy) return 1.20;
    if (level == hard) return 0.85;
    return 1.0;
  }

  static double incomeMultiplier(WorldState world, int nationId) =>
      nationId == world.playerNation ? playerIncome(world.difficultyLevel) : aiIncome(world.difficultyLevel);

  static double manpowerMultiplier(WorldState world, int nationId) =>
      nationId == world.playerNation ? playerManpower(world.difficultyLevel) : 1.0;

  static String name(int level) {
    if (level == easy) return 'Easy';
    if (level == hard) return 'Hard';
    return 'Normal';
  }
}
