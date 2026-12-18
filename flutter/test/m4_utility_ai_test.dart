// M4 from the C# suite: utility AI for every nation, with the full decision log
// persisted. Ported case for case from M4_UtilityAiTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation([int seed = 404]) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('EveryAiNationScoresItsOptions_AndRecordsThem', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    simulation.advanceTo(48, false);

    int nationsWithDecisions = 0;
    for (int i = 1; i < world.nations.length; i++) {
      if (i == world.playerNation) continue;
      final List<DecisionRecord> decisions = world.decisions.forNation(i);
      if (decisions.isEmpty) continue;
      nationsWithDecisions++;
      final DecisionRecord record = decisions[decisions.length - 1];
      expect(record.factors.length, greaterThan(0),
          reason: 'a decision without factors cannot be explained');
      expect(record.alternatives.length, greaterThan(1),
          reason: 'the AI must have weighed alternatives');
      expect(record.weightAggression, inInclusiveRange(0.0, 1.0));
      expect(record.weightCaution, inInclusiveRange(0.0, 1.0));
      expect(record.weightTrade, inInclusiveRange(0.0, 1.0));
      expect(record.weightRevenge, inInclusiveRange(0.0, 1.0));
    }
    expect(nationsWithDecisions, greaterThan(40),
        reason: 'expected decisions from most AI nations, got $nationsWithDecisions');
  });

  test('ThePlayerNationIsNotDrivenByTheAi', () {
    final Simulation simulation = newSimulation();
    simulation.advanceTo(48, false);
    expect(simulation.world.decisions.forNation(simulation.world.playerNation), isEmpty);
  });

  test('TheSameSeedGivesTheSameDecisions', () {
    final Simulation first = newSimulation(31337);
    final Simulation second = newSimulation(31337);
    first.advanceTo(400, false);
    second.advanceTo(400, false);
    expect(first.save(), second.save());
    expect(first.world.decisions.count, second.world.decisions.count);
  });

  test('TheDecisionLogSurvivesSaveAndLoad', () {
    final Simulation simulation = newSimulation(8);
    simulation.advanceTo(200, false);
    final int before = simulation.world.decisions.count;
    final Simulation loaded = Simulation.load(simulation.save(), map, SimulationConfig());
    expect(loaded.world.decisions.count, before);
    final DecisionRecord original = simulation.world.decisions.all[before - 1];
    final DecisionRecord copy = loaded.world.decisions.all[before - 1];
    expect(copy.nation, original.nation);
    expect(copy.action, original.action);
    expect(copy.factors.length, original.factors.length);
    expect(copy.score, closeTo(original.score, 0.001));
  });
}
