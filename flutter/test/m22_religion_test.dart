// M22 from the C# suite: the map's real per-province faith shares reach the world, a
// province that does not share its ruler's faith grows restless, and unrest costs the
// treasury money. Ported case for case from M22_ReligionTests.cs. The shares come
// from present-day demography, so the modern map is the one under test, exactly as
// the C# cases do it.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/sim_systems/economy_system.dart';
import 'package:imperium/src/sim/sim_systems/religion_system.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap old;
  late ProvinceMap modern;

  setUpAll(() async {
    old = await GameAssets.loadMap('1936');
    modern = await GameAssets.loadMap('2026');
  });

  int tag(ProvinceMap map, String code) {
    for (final NationDefinition nation in map.nations.cast<NationDefinition>()) {
      if (nation.tag.toUpperCase() == code.toUpperCase()) return nation.id;
    }
    throw StateError('no nation $code');
  }

  Simulation modernWorld(int seed) =>
      Simulation.createNew(modern, seed, SimulationConfig(), tag(modern, 'EGY'));

  int withData(WorldState world) =>
      world.provinces.where((ProvinceState p) => ReligionSystem.total(p) > 0).length;

  test('The1936MapCarriesNoReligionDataAndSaysSoByStayingQuiet', () {
    final Simulation simulation = Simulation.createNew(old, 70, SimulationConfig(), 1);
    expect(withData(simulation.world), 0);
    ReligionSystem.monthly(simulation);
    for (final ProvinceState province in simulation.world.provinces) {
      expect(province.unrest, 0);
    }
  });

  test('TheProvincesCarryTheRealFaithShares', () {
    final Simulation simulation = modernWorld(71);
    expect(withData(simulation.world), greaterThan(1000),
        reason: 'the map religion data should reach most provinces, found ${withData(simulation.world)}');
  });

  test('EveryNationGetsTheFaithMostOfItsPeopleFollow', () {
    final Simulation simulation = modernWorld(72);
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (world.provinces.where((ProvinceState p) => p.controller == nation.id).isEmpty) continue;
      expect(nation.stateReligion, inInclusiveRange(0, ReligionSlot.count - 1));
    }
    final NationState egypt = world.nations[tag(simulation.map, 'EGY')];
    expect(egypt.stateReligion, ReligionSlot.muslim);
  });

  test('AProvinceOfAnotherFaithGrowsRestlessAndOneOfTheRulersFaithDoesNot', () {
    // the shares are country-level in the sources, so the pressure appears where it
    // really would: when ground changes hands
    final Simulation simulation = modernWorld(73);
    final WorldState world = simulation.world;
    int province = -1;
    for (int i = 0; i < world.provinces.length && province < 0; i++) {
      if (ReligionSystem.total(world.provinces[i]) > 0) province = i;
    }
    expect(province, greaterThanOrEqualTo(0), reason: 'the modern map carries faith shares');
    final ProvinceState target = world.provinces[province];
    final int homeFaith = ReligionSystem.dominant(target);

    NationState? foreignRuler;
    for (int i = 1; i < world.nations.length && foreignRuler == null; i++) {
      if (world.nations[i].stateReligion != homeFaith && !world.nations[i].isDefeated) {
        foreignRuler = world.nations[i];
      }
    }
    expect(foreignRuler, isNotNull);

    int loyal = -1;
    for (int i = 0; i < world.provinces.length && loyal < 0; i++) {
      final ProvinceState otherProvince = world.provinces[i];
      final NationState? ruler = world.nation(otherProvince.controller);
      if (i == province || ruler == null || ReligionSystem.total(otherProvince) <= 0) continue;
      if (ReligionSystem.dominant(otherProvince) == ruler.stateReligion) loyal = i;
    }
    expect(loyal, greaterThanOrEqualTo(0));

    // the same ground, now under a ruler of another faith
    target.unrest = 10;
    world.provinces[loyal].unrest = 10;
    target.controller = foreignRuler!.id;
    ReligionSystem.monthly(simulation);

    expect(target.unrest, greaterThan(10), reason: 'a province of another faith gets more restless');
    expect(world.provinces[loyal].unrest, 10);
  });

  test('UnrestCostsTheTreasuryMoney', () {
    final Simulation calm = modernWorld(74);
    final Simulation restless = modernWorld(74);
    final NationState calmPlayer = calm.world.nations[calm.world.playerNation];
    final NationState restlessPlayer = restless.world.nations[restless.world.playerNation];
    calmPlayer.treasury = 2000;
    restlessPlayer.treasury = 2000;
    for (final ProvinceState province in restless.world.provinces) {
      if (province.controller == restlessPlayer.id) province.unrest = 100;
    }
    final int calmBefore = calmPlayer.treasury;
    final int restlessBefore = restlessPlayer.treasury;

    EconomySystem.monthly(calm);
    EconomySystem.monthly(restless);

    expect(restlessPlayer.treasury - restlessBefore, lessThan(calmPlayer.treasury - calmBefore),
        reason: 'a country in unrest collects less than a calm one');
  });

  test('ReligionComesBackFromTheMapWhenASaveIsLoaded', () {
    final Simulation simulation = modernWorld(75);
    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    expect(withData(loaded), greaterThan(1000),
        reason: 'religion is map data and comes back with the map');
    final NationState egypt = loaded.nations[tag(simulation.map, 'EGY')];
    expect(egypt.stateReligion, ReligionSlot.muslim);
  });
}
