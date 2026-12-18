// M42 from the C# suite: natural resources. The country figures are the real 1936
// ones, a province's share follows the population the nation still holds, and a
// shortage is felt in the factories and in the street. Ported case for case from
// M42_ResourcesTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/economy/resources.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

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

  test('TheTableCarriesTheReal1936Figures', () {
    expect(Resources.annualOutput('USA', ResourceKind.oil), 148000);
    expect(Resources.annualOutput('SUN', ResourceKind.coal), 130000);
    expect(Resources.annualOutput('GBR', ResourceKind.rubber), 460);
    expect(Resources.annualOutput('EGY', ResourceKind.coal), 0);
    expect(Resources.annualOutput('EGY', ResourceKind.oil), 200);
  });

  test('TheModernMapFindsTheSameCountryThroughItsAlias', () {
    expect(Resources.annualOutput('SUN', ResourceKind.coal),
        Resources.annualOutput('RUS', ResourceKind.coal));
    expect(Resources.annualOutput('CHI', ResourceKind.coal),
        Resources.annualOutput('CHN', ResourceKind.coal));
  });

  test('OutputIsTheCountryFigureSplitOverTwelveMonths', () {
    final Simulation simulation = newSimulation(201);
    final WorldState world = simulation.world;
    final NationState usa = world.nations[tag('USA')];
    final List<ResourceLine> lines = Resources.compute(world, usa);

    // the United States holds all of its own provinces at the start, so it gets all
    // of its own oil
    expect(lines[ResourceKind.oil].output, inInclusiveRange(148000 / 12.0 * 0.99, 148000 / 12.0 * 1.01));
    expect(lines[ResourceKind.coal].ratio, greaterThanOrEqualTo(1.0));
  });

  test('EgyptStartsShortOfCoalAndTheFactoriesFeelIt', () {
    final Simulation simulation = newSimulation(202);
    final WorldState world = simulation.world;
    final NationState egypt = world.nations[tag('EGY')];
    final List<ResourceLine> lines = Resources.compute(world, egypt);

    expect(lines[ResourceKind.coal].output, closeTo(0.0, 0.001));
    expect(lines[ResourceKind.coal].need, greaterThan(0));
    expect(lines[ResourceKind.coal].ratio, closeTo(0.0, 0.001));
    // without coal or iron the factories still make something, but not all of it
    expect(Resources.weaponsMultiplier(lines), closeTo(0.55, 0.001));
    expect(Resources.goodsMultiplier(lines), closeTo(0.70, 0.001));
  });

  test('ASurplusIsSoldAndPaysTheTreasury', () {
    final Simulation simulation = newSimulation(203);
    final WorldState world = simulation.world;
    final NationState usa = world.nations[tag('USA')];
    final int before = usa.treasury;

    Resources.monthly(simulation);

    expect(usa.treasury, greaterThan(before),
        reason: 'the surplus of a resource-rich country should reach the treasury');
  });

  test('ACoalWinterRaisesUnrestInTheProvinces', () {
    final Simulation simulation = newSimulation(204);
    final WorldState world = simulation.world;
    final NationState egypt = world.nations[tag('EGY')];
    int province = -1;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller != egypt.id) continue;
      province = p;
      break;
    }
    expect(province, greaterThanOrEqualTo(0));
    world.provinces[province].unrest = 10;

    Resources.monthly(simulation);

    expect(world.provinces[province].unrest, greaterThan(10));
  });

  test('ResourcesAreDeterministicForTheSameSeed', () {
    final Simulation a = newSimulation(205);
    final Simulation b = newSimulation(205);
    final NationState nationA = a.world.nations[tag('ITA')];
    final NationState nationB = b.world.nations[tag('ITA')];

    final List<ResourceLine> linesA = Resources.compute(a.world, nationA);
    final List<ResourceLine> linesB = Resources.compute(b.world, nationB);

    for (int k = 0; k < Resources.kindCount; k++) {
      expect(linesA[k].output, closeTo(linesB[k].output, 0.000001));
      expect(linesA[k].need, closeTo(linesB[k].need, 0.000001));
    }
  });
}
