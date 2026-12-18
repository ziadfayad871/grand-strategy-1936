// M39 and M40 from the C# suite: the province card may only print what the
// supply system actually does (M39_SupplyEffectTests.cs), and the coordinates the
// move card prints while an army marches come from the movement system
// (M40_MarchingPositionTests.cs). Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/military/combat_system.dart';
import 'package:imperium/src/sim/military/movement_system.dart';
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

  test('AFullySuppliedArmyBringsAllItsStrengthAndADryOneBringsFortyFivePercent', () {
    expect(CombatSystem.supplyFactor(100), closeTo(1.0, 0.001));
    expect(CombatSystem.supplyFactor(0), closeTo(0.45, 0.001));
    expect(CombatSystem.supplyFactor(50), closeTo(0.725, 0.001));
    // a value outside the byte range cannot inflate the number the card prints
    expect(CombatSystem.supplyFactor(180), closeTo(1.0, 0.001));
    expect(CombatSystem.supplyFactor(-40), closeTo(0.45, 0.001));
  });

  test('SupplyGetsWeakerTheFurtherItRunsAndTheCapitalIsTheSource', () {
    final Simulation simulation = newSimulation(31);
    final WorldState world = simulation.world;
    final int capital = world.nation(world.playerNation)!.capitalProvince;

    expect(world.supplyDistance[capital], 0);
    expect(world.provinces[capital].supplyLevel, greaterThanOrEqualTo(90));

    // every province the engine reached has a level consistent with the distance
    // it recorded, so the card never shows a level the network did not produce
    final int perHop = simulation.config.supplyLossPerHop;
    int checkedProvinces = 0;
    for (int i = 0; i < world.supplyDistance.length; i++) {
      final int distance = world.supplyDistance[i];
      if (distance <= 0) continue;
      int expected = 100 - distance * perHop;
      if (expected < 10) expected = 10;
      if (expected > 100) expected = 100;
      if (world.provinces[i].controller == 0) continue;
      expect(world.provinces[i].supplyLevel, lessThanOrEqualTo(expected),
          reason: 'province $i at distance $distance');
      checkedProvinces++;
    }
    expect(checkedProvinces, greaterThan(10));
  });

  test('AStandingArmySitsOnItsProvinceCentre', () {
    final Simulation simulation = newSimulation(32);
    final WorldState world = simulation.world;
    final Army army = world.armiesOf(world.nations[world.playerNation].id)[0];
    army.moveTarget = -1;
    army.moveProgress = 0;

    final (double lon, double lat)? position = MovementSystem.positionOf(simulation, army);
    expect(position, isNotNull);
    expect(position!.$1, closeTo(map.provinces[army.provinceId].centerLon, 0.0001));
    expect(position.$2, closeTo(map.provinces[army.provinceId].centerLat, 0.0001));
  });

  test('AMarchingArmySitsBetweenItsProvinceAndTheOneItIsEntering', () {
    final Simulation simulation = newSimulation(33);
    final WorldState world = simulation.world;
    final int owner = world.nations[world.playerNation].id;
    final Army army = world.armiesOf(owner)[0];

    // two of the army's own provinces that touch: the march crosses that border
    int a = -1, b = -1;
    for (int p = 0; p < world.provinces.length && a < 0; p++) {
      if (world.provinces[p].controller != owner) continue;
      for (int k = 0; k < map.neighborCount(p); k++) {
        final int other = map.neighborAt(p, k);
        if (world.provinces[other].controller != owner) continue;
        a = p;
        b = other;
        break;
      }
    }
    expect(a, greaterThanOrEqualTo(0), reason: 'the nation has no two provinces that touch');

    army.provinceId = a;
    army.moveTarget = b;
    army.moveProgress = 50;

    final (double lon, double lat)? half = MovementSystem.positionOf(simulation, army);
    expect(half, isNotNull);
    expect(half!.$1,
        closeTo((map.provinces[a].centerLon + map.provinces[b].centerLon) / 2.0, 0.001));
    expect(half.$2,
        closeTo((map.provinces[a].centerLat + map.provinces[b].centerLat) / 2.0, 0.001));

    // the ends of the march are the two centres themselves, so the marker never
    // overshoots the province
    army.moveProgress = 0;
    expect(MovementSystem.positionOf(simulation, army)!.$1, closeTo(map.provinces[a].centerLon, 0.001));
    army.moveProgress = 100;
    expect(MovementSystem.positionOf(simulation, army)!.$1, closeTo(map.provinces[b].centerLon, 0.001));
  });
}
