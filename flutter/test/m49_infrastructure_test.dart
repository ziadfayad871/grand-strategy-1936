// M49 from the C# suite: roads and railways are counted where they are finished,
// and the march bonus the army actually gets comes from the same table the
// movement system reads. Ported case for case from M49_InfrastructureTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/economy/infrastructure.dart';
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

  int heldProvince(WorldState world, int nation, int skip) {
    int seen = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller != nation) continue;
      if (seen++ == skip) return p;
    }
    return -1;
  }

  test('RoadsAndRailwaysAreCountedOnlyWhenTheyAreFinished', () {
    final Simulation simulation = newSimulation(901);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int a = heldProvince(world, player.id, 0);
    final int b = heldProvince(world, player.id, 1);
    world.provinces[a].building = BuildingKind.roads;
    world.provinces[a].buildProgress = 100;
    world.provinces[b].building = BuildingKind.railway;
    world.provinces[b].buildProgress = 50;

    final InfrastructureReport report = Infrastructure.of(simulation, player);

    expect(report.roads, 1);
    expect(report.railways, 0);
    expect(report.provinces, world.countProvincesOf(player.id));
  });

  test('TheMarchBonusRisesWithTheRoads', () {
    final Simulation simulation = newSimulation(902);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int before = Infrastructure.of(simulation, player).averageMarch;

    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller != player.id) continue;
      world.provinces[p].building = BuildingKind.railway;
      world.provinces[p].buildProgress = 100;
    }

    final int after = Infrastructure.of(simulation, player).averageMarch;
    expect(after, greaterThan(before));
    expect(after, 100);
  });

  test('TheWeakestProvincesAreTheOnesWithTheLeastSupply', () {
    final Simulation simulation = newSimulation(903);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = heldProvince(world, player.id, 0);
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == player.id) world.provinces[p].supplyLevel = 80;
    }
    world.provinces[province].supplyLevel = 5;

    final InfrastructureReport report = Infrastructure.of(simulation, player);

    expect(report.weakest.length, greaterThan(0));
    expect(report.weakest[0].id, province);
    expect(report.averageSupply, lessThan(80));
  });
}
