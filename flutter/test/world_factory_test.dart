import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world_factory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;
  late WorldState world;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
    world = WorldFactory.create(map, 1936, SimulationConfig(), 1);
  });

  test('WorldFactory creates one nation state per map nation', () {
    expect(world.nations.length, map.nations.length);
    expect(world.provinces.length, map.provinceCount);
    expect(world.playerNation, 1);
    expect(world.seed, 1936);
    expect(world.tick, 0);
    expect(world.events.count, 1);
    expect(world.events[0].type, EventType.simulationStarted);
  });

  test('Every nation but the neutral slot starts with a capital army', () {
    int expectedArmies = 0;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState n = world.nations[i];
      expect(n.stability, 70);
      expect(n.ministers.length, 4);
      if (n.capitalProvince >= 0) {
        expectedArmies++;
        expect(world.provinces[n.capitalProvince].isCapital, isTrue);
        expect(n.armyIds, isNotEmpty);
      }
    }
    expect(world.armies.length, expectedArmies);
    expect(expectedArmies, greaterThan(10));
  });

  test('Bases are seeded from the real 1936 table on the right provinces', () {
    expect(world.bases, isNotEmpty);
    for (final MilitaryBase base in world.bases) {
      expect(base.kind >= 1 && base.kind <= 3, isTrue);
      expect(world.provinces[base.provinceId].owner, greaterThan(0));
    }
    expect(world.nextBaseId, world.bases.length + 1);
  });

  test('Society seed gives provinces real literacy and health values', () {
    final int egypt = map.findNationByTag('EGY');
    expect(egypt, greaterThan(0));
    expect(world.nations[egypt].ministers.length, 4);
    int checked = 0;
    for (final ProvinceState p in world.provinces) {
      if (p.owner != egypt) continue;
      expect(p.literacy, inInclusiveRange(1, 95));
      expect(p.health, inInclusiveRange(1, 95));
      checked++;
    }
    expect(checked, greaterThan(0));
  });

  test('Same seed creates the same world, byte for byte', () {
    final WorldState other = WorldFactory.create(map, 1936, SimulationConfig(), 1);
    final Uint8List a = SaveCodec.write(world);
    final Uint8List b = SaveCodec.write(other);
    expect(b.length, a.length);
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) fail('byte $i differs');
    }
  });

  test('Created world survives a SaveCodec round trip', () {
    final Uint8List bytes = SaveCodec.write(world);
    final WorldState loaded = SaveCodec.readWorld(bytes, map);
    expect(loaded.rngState, world.rngState);
    expect(loaded.armies.length, world.armies.length);
    expect(loaded.generals.length, world.generals.length);
    expect(loaded.bases.length, world.bases.length);
    expect(loaded.organizations.length, world.organizations.length);
    expect(loaded.alliances.length, world.alliances.length);
    expect(loaded.events.count, world.events.count);
  });
}
