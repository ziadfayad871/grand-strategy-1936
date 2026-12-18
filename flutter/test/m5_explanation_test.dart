// M5 from the C# suite (M5_ExplanationTests.cs): "why did you attack me",
// rendered only from the recorded scores, in Arabic. Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/narrative/arabic_text.dart';
import 'package:imperium/src/sim/narrative/explanation_panel.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  DecisionRecord? latestAgainstAnotherNation(Simulation simulation) {
    final List<DecisionRecord> all = simulation.world.decisions.all;
    for (int i = all.length - 1; i >= 0; i--) {
      final DecisionRecord candidate = all[i];
      if (candidate.targetNation != 0 && candidate.targetNation != candidate.nation) return candidate;
    }
    return null;
  }

  DecisionRecord? findOne(Simulation simulation) {
    // the panel exists for the war case, so put the world in it and give the AI
    // time to act on it
    final int player = simulation.world.playerNation;
    int enemy = 0;
    for (int i = 1; i < simulation.world.nations.length; i++) {
      if (i == player) continue;
      enemy = i;
      break;
    }
    simulation.apply(
        SimCommand(CommandType.declareWar, enemy, simulation.world.tick, targetNation: player));
    simulation.world.paused = false;
    for (int attempt = 0; attempt < 6; attempt++) {
      simulation.advanceTo(simulation.world.tick + 400, false);
      final DecisionRecord? found = latestAgainstAnotherNation(simulation);
      if (found != null) return found;
    }
    return null;
  }

  test('TheExplanationIsBuiltFromTheRecordedDecision', () {
    final Simulation simulation = newSimulation(21);
    final DecisionRecord? record = findOne(simulation);
    expect(record, isNotNull);

    final Explanation explanation = ExplanationPanel.explain(
        simulation.world, record!.nation, record.targetNation, record.action)!;
    expect(explanation.decisionId, record.id);
    expect(explanation.factors, isNotEmpty);
    expect(explanation.alternatives, isNotEmpty);
    expect(explanation.alternatives.any((ExplainedAlternative a) => a.chosen), isTrue);
    expect(explanation.summary.trim(), isNotEmpty);
    expect(explanation.summary.contains('decided'), isTrue, reason: explanation.summary);
    expect(explanation.counterfactuals, isNotEmpty);
    expect(explanation.scoreText, ArabicText.signed(record.score));
  });

  test('EveryFactorNamedInThePanelWasActuallyComputed', () {
    final Simulation simulation = newSimulation(22);
    final DecisionRecord? record = findOne(simulation);
    expect(record, isNotNull);

    final Explanation explanation = ExplanationPanel.explain(
        simulation.world, record!.nation, record.targetNation, record.action)!;
    final List<String> expected = record.factors
        .map((ScoreContribution f) => ExplanationPanel.factorLabel(f.factor))
        .toList();
    final List<String> actual =
        explanation.factors.map((ExplainedFactor f) => f.label).toList();
    expected.sort();
    actual.sort();
    expect(actual, expected);

    // the panel ranks factors by absolute weight, so the biggest driver is first
    for (int i = 1; i < explanation.factors.length; i++) {
      expect(explanation.factors[i - 1].points.abs(),
          greaterThanOrEqualTo(explanation.factors[i].points.abs()));
    }
  });

  test('NumbersStayInLatinDigits', () {
    // the client asked for an English interface, so 1936 is written 1936 and never ١٩٣٦
    expect(ArabicText.digits(1936), '1936');
    expect(ArabicText.signed(42), '+42');
    expect(ArabicText.signed(-18), '-18');
    expect(ArabicText.duration(3).contains('3'), isTrue);
  });
}
