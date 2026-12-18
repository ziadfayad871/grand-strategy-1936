// M46 from the C# suite: schools and hospitals. Literacy and health are province
// numbers, the government pays for them every month, and the money shows up in
// what people can read and how fast research moves. Ported case for case from
// M46_SocietyTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/science/research.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/society.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  int tag(String code) {
    for (final NationDefinition nation in map.nations.cast<NationDefinition>()) {
      if (nation.tag.toUpperCase() == code.toUpperCase()) return nation.id;
    }
    throw StateError('no nation $code');
  }

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  int firstHeld(WorldState world, int nation) {
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == nation) return p;
    }
    return -1;
  }

  test('TheCountryStartsWithItsOwnFigures', () {
    final Simulation simulation = newSimulation(601);
    final WorldState world = simulation.world;
    final int egypt = tag('EGY');
    final int britain = tag('GBR');

    expect(Society.literacyOf(world, britain), greaterThan(Society.literacyOf(world, egypt)));
    expect(Society.literacyOf(world, egypt), inInclusiveRange(10, 30));
  });

  test('SpendingAboveTheLineRaisesLiteracyAndCostsMoney', () {
    final Simulation simulation = newSimulation(602);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeld(world, player.id);
    world.provinces[province].literacy = 20;
    player.educationSpend = 25;
    player.healthSpend = 25;
    player.treasury = 100000;
    final int before = world.provinces[province].literacy;
    final int cost = Society.monthlyCost(world, player);
    final int treasury = player.treasury;

    Society.monthly(simulation);

    expect(cost, greaterThan(0));
    expect(player.treasury, treasury - cost);
    expect(world.provinces[province].literacy, greaterThan(before));
  });

  test('AnUnpaidBillBuysNothing', () {
    final Simulation simulation = newSimulation(603);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeld(world, player.id);
    world.provinces[province].literacy = 40;
    world.provinces[province].health = 40;
    player.educationSpend = 30;
    player.healthSpend = 30;
    player.treasury = 0;

    Society.monthly(simulation);

    expect(world.provinces[province].literacy, lessThan(40));
    expect(player.treasury, 0);
  });

  test('ALiterateCountryResearchesFaster', () {
    final Simulation simulation = newSimulation(604);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == player.id) world.provinces[p].literacy = 10;
    }
    final int slow = ResearchSystem.pointsPerMonth(world, player.id);
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == player.id) world.provinces[p].literacy = 90;
    }

    expect(ResearchSystem.pointsPerMonth(world, player.id), greaterThan(slow));
  });

  test('LiteracyHealthAndSpendingSurviveASaveAndLoad', () {
    final Simulation original = newSimulation(605);
    final WorldState world = original.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeld(world, player.id);
    world.provinces[province].literacy = 66;
    world.provinces[province].health = 55;
    player.educationSpend = 22;
    player.healthSpend = 18;

    final Simulation restored = Simulation.load(original.save(), map, SimulationConfig());

    expect(restored.world.provinces[province].literacy, 66);
    expect(restored.world.provinces[province].health, 55);
    expect(restored.world.nations[restored.world.playerNation].educationSpend, 22);
    expect(restored.world.nations[restored.world.playerNation].healthSpend, 18);
    expect(restored.save(), original.save());
  });
}
