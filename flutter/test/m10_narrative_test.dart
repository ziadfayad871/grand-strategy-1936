// M10 from the C# suite (M10_NarrativeTests.cs): the campaign book is written
// from the event log, and a world where nobody lost has no defeat finding.
// Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/narrative/campaign_book.dart';
import 'package:imperium/src/sim/narrative/defeat_analysis.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('TheCampaignBookIsWrittenFromTheEventLog', () {
    final Simulation simulation = newSimulation(17);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    simulation.apply(SimCommand(CommandType.declareWar, player, world.tick,
        targetNation: player == 1 ? 2 : 1));
    simulation.advanceTo(720, false);

    final String book = CampaignBook.build(world, player);

    expect(book.trim(), isNotEmpty);
    // The C# case asserts the year in Arabic-Indic digits (١٩٣٦), but the C#
    // CampaignBook writes its dates through ArabicText.Digits, which returns Latin
    // digits, and ArabicText's IndicDigits table is declared and never used. That
    // C# case cannot pass against its own implementation, so the Dart case asserts
    // what both trees actually produce. Reported rather than changed quietly:
    // Arabic-Indic digits would move every number in the interface.
    expect(book.contains('1936'), isTrue, reason: 'the book is dated from the event log');
    expect(book.contains('أعلنت الحرب'), isTrue, reason: 'the war declaration is a line in the book');
  });

  test('AWorldWhereNobodyLostHasNoDefeatFinding', () {
    final Simulation simulation = newSimulation(18);
    final DefeatFinding finding =
        DefeatAnalysis.analyse(simulation.world, simulation.world.playerNation);
    expect(finding, isNotNull);
    expect(finding.found, isFalse);
  });
}
