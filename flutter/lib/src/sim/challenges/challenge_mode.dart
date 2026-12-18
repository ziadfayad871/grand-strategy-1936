// Port of src/GrandStrategy.Sim/Challenges/ChallengeMode.cs.
//
// Same-start challenges and the daily challenge. The seed of a daily challenge
// is the date itself, so every player who opens it that day plays the same
// world, and the leaderboard compares like with like.
import '../../core/deterministic_random.dart';
import '../sim_model.dart';

/// A result a player can compare: the same start, the same seed, and what each
/// player made of it.
class ChallengeResult {
  String player = '';
  int seed = 0;
  int nation = 0;
  int provinces = 0;
  int population = 0;
  int treasury = 0;
  int survivedTicks = 0;
  bool survived = false;
  int score = 0;

  String toLine() => '$player: $score ($provinces provinces, ${population}k people, '
      'survived $survivedTicks ticks)';
}

class ChallengeMode {
  static const int dailySalt = 0x5DEECE66D;

  static int dailySeed(int year, int month, int day) {
    final int raw = year * 10000 + month * 100 + day;
    final DeterministicRandom rng = DeterministicRandom(raw ^ dailySalt);
    return rng.nextULong();
  }

  static ChallengeResult score(WorldState world, String player) {
    final NationState? nation = world.nation(world.playerNation);
    final ChallengeResult result = ChallengeResult()
      ..player = player
      ..seed = world.seed
      ..nation = world.playerNation
      ..provinces = world.countControlledBy(world.playerNation)
      ..population = world.totalPopulationOf(world.playerNation)
      ..treasury = nation != null ? nation.treasury : 0
      ..survivedTicks = world.tick
      ..survived = nation != null && !nation.isDefeated;
    int points = result.provinces * 10 + result.population ~/ 100 + result.treasury ~/ 10;
    if (!result.survived) points = points ~/ 3;
    result.score = points;
    return result;
  }

  static List<ChallengeResult> leaderboard(Iterable<ChallengeResult> results) {
    final List<ChallengeResult> list = List<ChallengeResult>.of(results);
    list.sort((ChallengeResult a, ChallengeResult b) => b.score.compareTo(a.score));
    return list;
  }
}
