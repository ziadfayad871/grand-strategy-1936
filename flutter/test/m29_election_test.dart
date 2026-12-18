// M29 from the C# suite (M29_ElectionTests.cs): a republic votes, a monarchy
// does not, and the parliament always adds up to a hundred seats. Ported case
// for case. (The early-election cases in M37_ResearchTreeTests.cs are in
// m39_election_test.dart.)
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/parties.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('EveryNationHasAParliamentThatAddsUpToAHundred', () {
    final Simulation simulation = newSimulation(5);
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      int total = 0;
      for (int p = 0; p < Parties.count; p++) {
        total += world.nations[i].partyShare[p];
      }
      expect(total, 100, reason: 'parliament of ${world.nations[i].nameArabic} does not add up');
    }
  });

  test('ARepublicHoldsItsElectionWhenTheTermEnds', () {
    final Simulation simulation = newSimulation(6);
    final WorldState world = simulation.world;
    final NationState player = world.nation(world.playerNation)!;
    player.government = Government.republic;
    player.nextElectionTick = world.tick + 1;

    simulation.advanceOneTick();
    simulation.advanceOneTick();

    expect(
        world.events.all
            .any((SimEvent e) => e.type == EventType.electionHeld && e.actor == player.id),
        isTrue);
    expect(player.nextElectionTick, greaterThan(world.tick));
    expect(player.rulingParty, lessThan(Parties.count));
  });

  test('AMonarchyNeverHoldsAnElection', () {
    final Simulation simulation = newSimulation(7);
    final WorldState world = simulation.world;
    final NationState player = world.nation(world.playerNation)!;
    player.government = Government.monarchy;
    player.nextElectionTick = world.tick + 1;

    for (int i = 0; i < 10; i++) {
      simulation.advanceOneTick();
    }

    expect(
        world.events.all
            .any((SimEvent e) => e.type == EventType.electionHeld && e.actor == player.id),
        isFalse);
  });
}
