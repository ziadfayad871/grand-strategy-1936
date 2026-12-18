// M39 from the C# suite: the vote can be called early. It costs the turnout money,
// it unsettles the country, and a government with no elections cannot call one at
// all. Ported case for case from M39_ElectionTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/sim_systems/election_system.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('ARepublicCanCallTheVoteEarlyAndPaysForIt', () {
    final Simulation simulation = newSimulation(81);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.government = Government.republic;
    player.treasury = 500;
    player.stability = 70;
    final int before = player.nextElectionTick;

    final CommandResult result = simulation.apply(SimCommand(CommandType.callElection, player.id, 0));

    expect(result.accepted, isTrue);
    expect(player.treasury, 500 - ElectionSystem.turnoutCost);
    expect(player.nextElectionTick, isNot(before));
    // the early call costs 2 of stability, then the vote itself moves it: the
    // ruling party kept its place
    expect(player.stability, 71);
  });

  test('AMonarchyCannotCallAnElection', () {
    final Simulation simulation = newSimulation(82);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.government = Government.monarchy;
    player.treasury = 500;

    final CommandResult result = simulation.apply(SimCommand(CommandType.callElection, player.id, 0));

    expect(result.accepted, isFalse);
    expect(player.treasury, 500);
  });
}
