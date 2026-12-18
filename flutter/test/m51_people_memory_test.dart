// M51 from the C# suite: the people's memory. What happened in a province is
// remembered, it keeps a floor under unrest, and the anger at the nation that did
// it is reported as it stands. Ported case for case from M51_PeopleMemoryTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/narrative/people_memory.dart';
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

  int firstHeld(WorldState world, int nation) {
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == nation) return p;
    }
    return -1;
  }

  test('AProvinceThatRemembersAnOccupationDoesNotSettleBelowItsMemory', () {
    final Simulation simulation = newSimulation(1101);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeld(world, player.id);
    world.tick = 500;
    world.provinces[province].unrest = 5;
    // taken last month, still remembered
    world.provinces[province].occupiedSince = world.tick - 1;
    world.provinces[province].occupiedFrom = player.id;

    PeopleMemory.monthly(simulation);

    expect(world.provinces[province].unrest, greaterThan(5));
    expect(world.provinces[province].unrest, lessThanOrEqualTo(PeopleMemory.unrestFloor));
  });

  test('AnOldOccupationIsForgottenByTheFloor', () {
    final Simulation simulation = newSimulation(1102);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeld(world, player.id);
    world.provinces[province].unrest = 5;
    world.provinces[province].occupiedSince =
        world.tick - (PeopleMemory.monthsOfLivingMemory + 2) * simulation.config.economyTicks;

    PeopleMemory.monthly(simulation);

    expect(world.provinces[province].unrest, 5);
  });

  test('TheReportCarriesTheRecentLinesAndTheGrievances', () {
    final Simulation simulation = newSimulation(1103);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeld(world, player.id);
    world.provinces[province].memory.add(
        ProvinceMemoryEntry(world.tick, ProvinceMemoryKind.occupied, 2, player.id, province));
    player.grievances[2] = 70;
    player.grievances[3] = 20;

    final PeopleMemoryReport report = PeopleMemory.of(simulation, player);

    expect(report.recent.length, greaterThan(0));
    expect(report.recent[0].provinceName, world.provinces[province].name);
    expect(report.grievances.length, greaterThanOrEqualTo(2));
    expect(report.grievances[0].key.id, 2);
    expect(report.grievances[0].value, greaterThanOrEqualTo(report.grievances[1].value));
  });
}
