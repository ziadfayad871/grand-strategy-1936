// M35 from the C# suite: population is a model, not a flat rate. Food, water,
// health, stability, jobs, war and emigration each push the monthly rate, and the
// province keeps both the rate and the reason. Ported case for case from
// M35_DemographyTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/economy/demography.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  int tag(String code) {
    for (final NationDefinition nation in map.nations.cast<NationDefinition>()) {
      if (nation.tag.toUpperCase() == code.toUpperCase()) return nation.id;
    }
    throw StateError('no nation $code');
  }

  Simulation create(int seed) => Simulation.createNew(map, seed, SimulationConfig(), tag('EGY'));

  int firstOwned(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller == world.playerNation) return i;
    }
    return -1;
  }

  test('AFedStableProvinceGrowsAndSaysWhy', () {
    final Simulation simulation = create(501);
    final WorldState world = simulation.world;
    final int id = firstOwned(simulation);
    final ProvinceState province = world.provinces[id];
    final NationState nation = world.nations[province.controller];
    nation.stability = 80;
    province.food = province.population;
    province.water = province.population;
    province.goods = province.population;
    province.unrest = 0;
    final int before = province.population;

    Demography.monthly(simulation);

    expect(province.population, greaterThan(before),
        reason: 'a fed province grows: ${province.population} vs $before');
    expect(province.growthPermille, greaterThan(0));
    expect(province.growthReason, isNot(GrowthReason.none));
  });

  test('HungerAndThirstShrinkItAndNameTheReason', () {
    final Simulation simulation = create(502);
    final WorldState world = simulation.world;
    final int id = firstOwned(simulation);
    final ProvinceState province = world.provinces[id];
    province.food = 0;
    province.water = 0;
    final int before = province.population;

    Demography.monthly(simulation);

    expect(province.population, lessThan(before),
        reason: 'shortage costs people: pop=${province.population} before=$before '
            'permille=${province.growthPermille} reason=${province.growthReason}');
    expect(province.growthPermille, lessThan(0));
    expect(
        province.growthReason == GrowthReason.water || province.growthReason == GrowthReason.food, isTrue);
  });

  test('AWarKillsAndIsNamedAsTheReason', () {
    final Simulation simulation = create(503);
    final WorldState world = simulation.world;
    final int id = firstOwned(simulation);
    final ProvinceState province = world.provinces[id];
    final NationState nation = world.nations[province.controller];
    province.food = province.population;
    province.water = province.population;
    province.goods = province.population;
    nation.stability = 80;
    nation.warExhaustion = 90;
    nation.atWarWith.add(tag('LBY'));
    final int before = province.population;

    Demography.monthly(simulation);

    expect(province.population, lessThan(before), reason: 'a long war costs people');
    expect(province.growthReason, GrowthReason.war);
  });

  test('UnrestEmptiesTheProvince', () {
    final Simulation simulation = create(504);
    final WorldState world = simulation.world;
    final int id = firstOwned(simulation);
    final ProvinceState province = world.provinces[id];
    world.nations[province.controller].stability = 70;
    province.unrest = 95;
    final int before = province.population;

    Demography.monthly(simulation);

    expect(province.population, lessThan(before),
        reason: 'unrest empties: pop=${province.population} before=$before '
            'permille=${province.growthPermille} reason=${province.growthReason}');
    expect(province.growthReason, GrowthReason.emigration);
  });

  test('TheRateNeverRunsAwayAndTheWorldStaysStable', () {
    final Simulation simulation = create(505);
    for (int month = 0; month < 12; month++) {
      Demography.monthly(simulation);
    }
    final WorldState world = simulation.world;
    for (int i = 0; i < world.provinces.length; i++) {
      final ProvinceState province = world.provinces[i];
      expect(province.growthPermille,
          inInclusiveRange(-Demography.maxLossPermille, Demography.maxGrowthPermille));
      expect(province.population, greaterThanOrEqualTo(1));
    }
  });
}
