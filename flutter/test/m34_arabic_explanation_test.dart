// M34 from the C# suite (M34_ArabicExplanationTests.cs): the "why did it attack
// me" screen is written in Arabic by the simulation itself, so the Arabic
// interface never has to translate an English sentence after the fact. Ported
// case for case; the browser fixture dump is ported as a test that writes the
// same file, because a fixture that is never written is a fixture that rots.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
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

  bool hasArabic(String text) {
    for (int i = 0; i < text.length; i++) {
      final int c = text.codeUnitAt(i);
      if (c >= 0x0600 && c <= 0x06FF) return true;
    }
    return false;
  }

  bool hasLatin(String text) {
    for (int i = 0; i < text.length; i++) {
      final int c = text.codeUnitAt(i);
      if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) return true;
    }
    return false;
  }

  DecisionRecord? findOne(Simulation simulation) {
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
      final List<DecisionRecord> all = simulation.world.decisions.all;
      for (int i = all.length - 1; i >= 0; i--) {
        final DecisionRecord candidate = all[i];
        if (candidate.targetNation != 0 && candidate.targetNation != candidate.nation) {
          return candidate;
        }
      }
    }
    return null;
  }

  test('TheExplanationIsWrittenInArabicWithNoEnglishLeft', () {
    final Simulation simulation = newSimulation(21);
    final DecisionRecord? record = findOne(simulation);
    expect(record, isNotNull);

    final Explanation explanation = ExplanationPanel.explain(
        simulation.world, record!.nation, record.targetNation, record.action)!;
    expect(explanation, isNotNull);

    expect(hasArabic(explanation.summaryArabic), isTrue,
        reason: 'the Arabic summary has no Arabic in it');
    expect(hasLatin(explanation.summaryArabic), isFalse,
        reason: 'the Arabic summary still carries English: ${explanation.summaryArabic}');
    expect(hasArabic(explanation.actionLabelArabic), isTrue);
    expect(hasLatin(explanation.actionLabelArabic), isFalse);
    expect(explanation.counterfactualsArabic, isNotEmpty);
    for (final String line in explanation.counterfactualsArabic) {
      expect(hasLatin(line), isFalse, reason: 'counterfactual still English: $line');
    }
    for (final ExplainedFactor factor in explanation.factors) {
      expect(hasArabic(factor.labelArabic), isTrue, reason: factor.labelArabic);
      expect(hasLatin(factor.labelArabic), isFalse, reason: factor.labelArabic);
    }
    for (final ExplainedAlternative alternative in explanation.alternatives) {
      expect(hasLatin(alternative.labelArabic), isFalse, reason: alternative.labelArabic);
    }
  });

  test('DumpsTheArabicPanelForTheBrowserFixture', () {
    final Simulation simulation = newSimulation(21);
    final DecisionRecord? record = findOne(simulation);
    if (record == null) return;
    final Explanation? explanation = ExplanationPanel.explain(
        simulation.world, record.nation, record.targetNation, record.action);
    if (explanation == null) return;

    final Map<String, dynamic> dump = <String, dynamic>{
      'summaryArabic': explanation.summaryArabic,
      'actionArabic': explanation.actionLabelArabic,
      'counterfactualsArabic': explanation.counterfactualsArabic,
      'factorsArabic': explanation.factors.map((ExplainedFactor f) => f.labelArabic).toList(),
      'alternativesArabic':
          explanation.alternatives.map((ExplainedAlternative a) => a.labelArabic).toList(),
    };
    final File out = File('${Directory.systemTemp.path}/why-ar.json');
    out.writeAsStringSync(jsonEncode(dump));
    expect(out.existsSync(), isTrue);
    expect(out.lengthSync(), greaterThan(20));
  });
}
