import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/map/sea_zones.dart';
import 'package:imperium/src/sim/commands.dart';

void main() {
  test('a tap on the water names the sea it landed in', () {
    expect(SeaZones.byId(SeaZones.nearest(18, 35)).name, 'Mediterranean');
    expect(SeaZones.byId(SeaZones.nearest(38.5, 20)).name, 'Red Sea');
    expect(SeaZones.byId(SeaZones.nearest(51, 27)).name, 'Persian Gulf');
    expect(SeaZones.byId(SeaZones.nearest(-30, 20)).name, 'North Atlantic');
    expect(SeaZones.byId(SeaZones.nearest(150, -20)).name, 'Coral Sea');
    // the same point always names the same water
    expect(SeaZones.nearest(0, 0), SeaZones.nearest(0, 0));
  });

  test(
    'a fleet puts to sea from its port, sails a sea over, and puts in again',
    () {
      final bridge = GameBridge(
        File('assets/maps/world-2026.gsmap').readAsBytesSync(),
      )..newGame('EGY', false, 1);
      final sim = bridge.simulation!;
      final player = sim.world.nation(sim.world.playerNation)!;
      final port = sim.world.provinces.firstWhere(
        (p) => p.controller == player.id && sim.map.provinces[p.id].isCoastal,
      );
      final build = bridge.command(CommandType.buildFleet, provinceId: port.id);
      expect(build['accepted'], isTrue);
      final fleetId =
          (build['affectedArmyId'] as num?)?.toInt() ??
          sim.world.fleets.last.id;
      final portZones = SeaZones.zonesOfPort(
        sim.map.provinces[port.id].centerLon,
        sim.map.provinces[port.id].centerLat,
      );
      final int zone = portZones.first;

      // into the water the port opens onto
      expect(
        bridge.command(
          CommandType.sailFleet,
          armyId: fleetId,
          amount: zone,
        )['accepted'],
        isTrue,
      );
      expect(sim.world.fleets.firstWhere((f) => f.id == fleetId).seaZone, zone);

      // one sea over is fine, an ocean away is not
      final neighbours = SeaZones.all
          .where((z) => SeaZones.adjacent(zone, z.id))
          .map((z) => z.id);
      if (neighbours.isNotEmpty) {
        expect(
          bridge.command(
            CommandType.sailFleet,
            armyId: fleetId,
            amount: neighbours.first,
          )['accepted'],
          isTrue,
        );
        expect(
          bridge.command(
            CommandType.sailFleet,
            armyId: fleetId,
            amount: zone,
          )['accepted'],
          isTrue,
        );
      }
      final far = SeaZones.all.firstWhere(
        (z) => !SeaZones.adjacent(zone, z.id) && z.id != zone,
      );
      expect(
        bridge.command(
          CommandType.sailFleet,
          armyId: fleetId,
          amount: far.id,
        )['accepted'],
        isFalse,
      );

      // and home again
      expect(
        bridge.command(
          CommandType.unloadFleet,
          armyId: fleetId,
          provinceId: port.id,
        )['accepted'],
        isTrue,
      );
      final fleet = sim.world.fleets.firstWhere((f) => f.id == fleetId);
      expect(fleet.seaZone, -1);
      expect(fleet.provinceId, port.id);
      expect(
        bridge.command(
          CommandType.unloadFleet,
          armyId: fleetId,
          provinceId: port.id,
        )['accepted'],
        isFalse,
        reason: 'a fleet in port is not at sea to put in',
      );
    },
  );

  test('the sea card says what the water is called and who is in it', () {
    final bridge = GameBridge(
      File('assets/maps/world-2026.gsmap').readAsBytesSync(),
    )..newGame('EGY', false, 1);
    final Json card = bridge.seaZonePanel(SeaZones.nearest(18, 35));
    expect(card['ok'], isTrue);
    expect(card['name'], 'البحر المتوسط');
    expect(card['oceanName'], 'الأطلنطي');
    expect(card['neighbourNames'], isNotEmpty);
    expect(card['fleets'], isA<List<dynamic>>());
  });
}
