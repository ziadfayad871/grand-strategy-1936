// M35 from the C# suite: every pair of nations carries a relation, it is the same
// seen from either side, and a save brings it back exactly. Ported case for case
// from M35_RelationTests.cs.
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

  test('ANewWorldStartsWithEveryPairAtZero', () {
    final Simulation simulation = newSimulation(41);
    final WorldState world = simulation.world;
    expect(world.relations.length, world.nations.length * world.nations.length);
    expect(world.relation(1, 2), 0);
    expect(world.relation(2, 2), 100);
  });

  test('ARelationReadsTheSameFromBothSidesAndIsClamped', () {
    final Simulation simulation = newSimulation(42);
    final WorldState world = simulation.world;
    world.setRelation(1, 2, 35);
    expect(world.relation(1, 2), 35);
    expect(world.relation(2, 1), 35);
    world.setRelation(1, 2, 500);
    expect(world.relation(1, 2), 100);
    world.setRelation(1, 2, -500);
    expect(world.relation(2, 1), -100);
  });

  test('ASaveCarriesTheRelationsBack', () {
    final Simulation simulation = newSimulation(43);
    final WorldState world = simulation.world;
    world.setRelation(1, 2, 44);
    world.setRelation(1, 3, -37);
    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    expect(loaded.relation(1, 2), 44);
    expect(loaded.relation(2, 1), 44);
    expect(loaded.relation(3, 1), -37);
    expect(loaded.relation(2, 3), 0);
  });
}
