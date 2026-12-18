// M43 from the C# suite: water and dams. A dam waters the province it stands in,
// takes a little from the province next door, and does nothing at all until it is
// finished. Ported case for case from M43_WaterTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/economy/production_system.dart';
import 'package:imperium/src/sim/economy/water_system.dart';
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

  int firstHeldProvince(WorldState world, int nation) {
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == nation) return p;
    }
    return -1;
  }

  test('ADamWatersTheProvinceItStandsIn', () {
    final Simulation simulation = newSimulation(301);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int province = firstHeldProvince(world, player);
    expect(province >= 0, isTrue);
    final double before = ProductionSystem.waterOutput(simulation, world.provinces[province]);

    world.provinces[province].building = BuildingKind.dam;
    world.provinces[province].buildProgress = 100;
    final double after = ProductionSystem.waterOutput(simulation, world.provinces[province]);

    expect(after, greaterThan(before));
    expect(after, closeTo(before * ProductionSystem.damOwnBonus, 0.0001));
  });

  test('AnUnfinishedDamDoesNothing', () {
    final Simulation simulation = newSimulation(302);
    final WorldState world = simulation.world;
    final int province = firstHeldProvince(world, world.playerNation);
    final double before = ProductionSystem.waterOutput(simulation, world.provinces[province]);

    world.provinces[province].building = BuildingKind.dam;
    world.provinces[province].buildProgress = 40;
    final double after = ProductionSystem.waterOutput(simulation, world.provinces[province]);

    expect(after, closeTo(before, 0.0001));
  });

  test('TheProvinceNextToADamLosesWater', () {
    final Simulation simulation = newSimulation(303);
    final WorldState world = simulation.world;
    int province = -1, neighbour = -1;
    for (int p = 0; p < world.provinces.length && province < 0; p++) {
      if (world.provinces[p].controller != world.playerNation) continue;
      for (final int next in simulation.map.neighbors(p)) {
        if (world.provinces[next].controller != world.playerNation) continue;
        province = p;
        neighbour = next;
        break;
      }
    }
    expect(province >= 0 && neighbour >= 0, isTrue);
    final double before = ProductionSystem.waterOutput(simulation, world.provinces[neighbour]);

    world.provinces[province].building = BuildingKind.dam;
    world.provinces[province].buildProgress = 100;
    final double after = ProductionSystem.waterOutput(simulation, world.provinces[neighbour]);

    expect(after, lessThan(before));
    expect(after, closeTo(before * ProductionSystem.damNeighbourCost, 0.0001));
  });

  test('TheReportCountsTheDamsAndTheThirstiestProvinces', () {
    final Simulation simulation = newSimulation(304);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeldProvince(world, player.id);
    world.provinces[province].building = BuildingKind.dam;
    world.provinces[province].buildProgress = 100;

    final WaterReport report = WaterSystem.of(simulation, player);

    expect(report.dams.length, 1);
    expect(report.dams[0].id, province);
    expect(report.need, greaterThan(0));
    expect(report.supply, greaterThan(0));
    expect(report.percent, inInclusiveRange(0, 100));
    expect(report.stressed.length, greaterThan(0));
    expect(report.stressed.length, lessThanOrEqualTo(3));
  });
}
