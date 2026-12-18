// M28 from the C# suite: a nation can name its own subjects, and the list is
// derived from the world rather than stored anywhere. Ported case for case from
// M28_SubjectListTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/save_codec.dart';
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

  NationState other(Simulation simulation, int skip) {
    for (int i = 1; i < simulation.world.nations.length; i++) {
      if (i != skip && !simulation.world.nations[i].isDefeated) return simulation.world.nations[i];
    }
    throw StateError('no other nation');
  }

  test('ANationWithNoSubjectsListsNone', () {
    final Simulation simulation = newSimulation(131);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    expect(simulation.world.subjectsOf(player.id), isEmpty);
  });

  test('ASubjectAppearsInItsOverlordsList', () {
    final Simulation simulation = newSimulation(132);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState subject = other(simulation, player.id);
    subject.subject = SubjectKind.vassal;
    subject.overlord = player.id;

    final List<int> subjects = world.subjectsOf(player.id);

    expect(subjects.length, 1);
    expect(subjects[0], subject.id);
    expect(world.subjectsOf(subject.id), isEmpty);
  });

  test('AProtectorateCountsAsASubjectToo', () {
    final Simulation simulation = newSimulation(133);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState protectorate = other(simulation, player.id);
    protectorate.subject = SubjectKind.protectorate;
    protectorate.overlord = player.id;

    expect(world.subjectsOf(player.id), contains(protectorate.id));
  });

  test('ADefeatedSubjectDropsOffTheList', () {
    final Simulation simulation = newSimulation(134);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState subject = other(simulation, player.id);
    subject.subject = SubjectKind.vassal;
    subject.overlord = player.id;
    subject.isDefeated = true;

    expect(world.subjectsOf(player.id), isEmpty);
  });

  test('TheListFollowsTheWorldThroughASave', () {
    final Simulation simulation = newSimulation(135);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState subject = other(simulation, player.id);
    subject.subject = SubjectKind.vassal;
    subject.overlord = player.id;

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(loaded.subjectsOf(player.id), contains(subject.id));
  });
}
