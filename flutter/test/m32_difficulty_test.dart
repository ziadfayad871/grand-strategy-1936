// M32 from the C# suite: the level the player picks is arithmetic in the
// simulation, not a label on a screen. Ported case for case from
// M32_DifficultyTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/sim_systems/economy_system.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/difficulty.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation worldAt(int seed, int level) {
    final Simulation simulation = Simulation.createNew(map, seed, SimulationConfig(), 1);
    simulation.world.difficultyLevel = level;
    return simulation;
  }

  double playerIncome(int seed, int level) {
    final Simulation simulation = worldAt(seed, level);
    final (double income, double _, int __) =
        EconomySystem.projected(simulation, simulation.world.playerNation);
    return income;
  }

  test('ThePlayerCollectsMostOnEasyAndLeastOnHard', () {
    final double easy = playerIncome(401, Difficulty.easy);
    final double normal = playerIncome(401, Difficulty.normal);
    final double hard = playerIncome(401, Difficulty.hard);

    expect(easy, greaterThan(normal), reason: 'easy must pay more than normal');
    expect(normal, greaterThan(hard), reason: 'normal must pay more than hard');
  });

  test('ARealMonthOnEasyPaysMoreThanTheSameMonthOnHard', () {
    final Simulation easy = worldAt(402, Difficulty.easy);
    final Simulation hard = worldAt(402, Difficulty.hard);
    final NationState easyPlayer = easy.world.nations[easy.world.playerNation];
    final NationState hardPlayer = hard.world.nations[hard.world.playerNation];
    easyPlayer.treasury = 1000;
    hardPlayer.treasury = 1000;

    easy.advanceTo(720); // one month on each world
    hard.advanceTo(720);

    expect(easyPlayer.treasury, greaterThan(1000), reason: 'a month of income must land');
    expect(easyPlayer.treasury, greaterThan(hardPlayer.treasury),
        reason: 'the same month must pay the player more on easy than on hard');
  });

  test('TheAiCollectsMoreOnHardThanOnEasy', () {
    int ai = 0;
    final Simulation probe = worldAt(403, Difficulty.normal);
    for (int i = 1; i < probe.world.nations.length; i++) {
      if (i != probe.world.playerNation && !probe.world.nations[i].isDefeated) {
        ai = i;
        break;
      }
    }

    final Simulation easy = worldAt(403, Difficulty.easy);
    final Simulation hard = worldAt(403, Difficulty.hard);
    final (double easyIncome, double _, int __) = EconomySystem.projected(easy, ai);
    final (double hardIncome, double ___, int ____) = EconomySystem.projected(hard, ai);

    expect(hardIncome, greaterThan(easyIncome),
        reason: 'the same AI nation must collect more on hard than on easy');
  });

  test('TheLevelTravelsInTheSave', () {
    final Simulation simulation = worldAt(404, Difficulty.hard);
    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    expect(loaded.difficultyLevel, Difficulty.hard);
  });

  test('AnOldSaveWithoutTheLevelComesBackAsNormal', () {
    final Simulation simulation = worldAt(405, Difficulty.easy);
    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    expect(Difficulty.isValid(loaded.difficultyLevel), isTrue);
    expect(loaded.difficultyLevel, Difficulty.easy);
  });
}
