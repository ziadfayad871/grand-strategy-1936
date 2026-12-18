// M7 from the C# suite (M7_ScenarioChallengeTests.cs): custom scenarios that
// survive a share link, and the daily challenge everybody plays the same.
// Ported case for case. The engine side is lib/src/sim/scenarios/scenario_editor.dart
// and lib/src/sim/challenges/challenge_mode.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/challenges/challenge_mode.dart';
import 'package:imperium/src/sim/scenarios/scenario_editor.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  test('AScenarioSurvivesTheShareLink', () {
    final ScenarioDefinition definition = ScenarioDefinition()
      ..name = 'War 1936'
      ..era = '1936'
      ..seed = 4242
      ..playerNation = 3;
    definition.overrides.add(ScenarioProvinceOverride()
      ..provinceId = 12
      ..owner = 4);
    definition.overrides.add(ScenarioProvinceOverride()
      ..provinceId = 900
      ..owner = 7);
    definition.humanNations.add(3);
    definition.humanNations.add(9);

    final String code = ScenarioCodec.encode(definition);
    final ScenarioDefinition decoded = ScenarioCodec.decode(code);

    expect(decoded.name, definition.name);
    expect(decoded.era, definition.era);
    expect(decoded.seed, definition.seed);
    expect(decoded.playerNation, definition.playerNation);
    expect(decoded.overrides.length, definition.overrides.length);
    expect(decoded.overrides[0].provinceId, 12);
    expect(decoded.overrides[0].owner, 4);
    expect(decoded.humanNations.length, 2);
  });

  test('TheShareLinkCarriesTheScenario', () {
    final ScenarioDefinition definition = ScenarioDefinition()
      ..name = 'test'
      ..seed = 9
      ..playerNation = 2;
    final String link = ScenarioCodec.shareLink('https://example.test/s', definition);
    expect(link.startsWith('https://example.test/s'), isTrue);
    expect(link.length, greaterThan('https://example.test/s'.length));
  });

  test('TheDailyChallengeIsTheSameForEveryoneOnTheSameDay', () {
    final int first = ChallengeMode.dailySeed(1936, 12, 11);
    final int second = ChallengeMode.dailySeed(1936, 12, 11);
    final int otherDay = ChallengeMode.dailySeed(1936, 12, 12);
    expect(first, second);
    expect(first, isNot(otherDay));
  });

  test('ScoringAndTheLeaderboardUseTheWorld', () {
    final Simulation simulation = Simulation.createNew(map, 3, SimulationConfig(), 1);
    final ChallengeResult result = ChallengeMode.score(simulation.world, 'ziad');
    expect(result.player, 'ziad');
    expect(result.provinces, greaterThan(0));
    expect(result.survived, isTrue);
    expect(result.score, greaterThan(0));

    final ChallengeResult beaten = ChallengeResult()
      ..player = 'other'
      ..score = result.score - 1;
    final List<ChallengeResult> board =
        ChallengeMode.leaderboard(<ChallengeResult>[beaten, result]);
    expect(board[0].player, 'ziad');
  });
}
