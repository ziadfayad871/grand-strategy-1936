import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/map/hit_test.dart';
import 'package:imperium/src/map/map_canvas.dart';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/map/sea_zones.dart';

/// A real tap is a point on the map, not a province id: the shipped play map
/// has to answer a finger over Cairo with an Egyptian province, a finger over
/// France with a French one, and a finger in the open sea with nothing.
void main() {
  final ProvinceMap map =
      MapFormat.read(File('assets/maps/world-2026.gsmap').readAsBytesSync());
  final MapHitTester tester = MapHitTester(map);
  double x(double lon) =>
      (lon - map.minLon) / (map.maxLon - map.minLon) * MapViewport.mapWidth;
  double y(double lat) =>
      (map.maxLat - lat) / (map.maxLat - map.minLat) * MapViewport.mapHeight;

  String where(double lon, double lat) {
    final int id = tester.pick(x(lon), y(lat), 22);
    if (id < 0) return 'nothing';
    final p = map.provinces[id];
    return '${p.name} | ${map.nations[p.nationId].name}';
  }

  test('a tap over Cairo lands in Egypt', () {
    expect(where(31.24, 30.04), contains('Egypt'));
  });

  test('a tap over Paris lands in France', () {
    expect(where(2.35, 48.86), contains('France'));
  });

  test('a tap over Buenos Aires lands in Argentina', () {
    expect(where(-58.4, -34.6), contains('Argentina'));
  });

  test('a tap in open ocean far from any coast lands in no province', () {
    expect(where(70.0, -20.0), 'nothing');
  });

  test('the water is polygons, and a tap in it belongs to the sea', () {
    SeaZoneShapes.loadFromJson(
        File('assets/maps/sea-zones.json').readAsStringSync());
    final shapes = SeaZoneShapes.loaded!;
    final int? nearSicily = shapes.zoneAt(18.0, 35.0);
    expect(nearSicily, isNotNull, reason: 'open Mediterranean');
    expect(SeaZones.byId(shapes.waterOf(nearSicily!)).name, 'Mediterranean');
    final int? atlantic = shapes.zoneAt(-40.0, 20.0);
    expect(atlantic, isNotNull, reason: 'open Atlantic');
    expect(shapes.zoneAt(31.24, 30.04), isNull, reason: 'Cairo is land');
  });

  test('a tap in water near a coast falls back to the nearest province', () {
    // documented behaviour of the 22 px tap radius: at world scale that is
    // about two degrees, so a finger just off a coast picks the coast
    expect(where(18.0, 35.0), contains('Italy'));
  });
}

/// The water is a polygon now, so a tap in the water belongs to the sea even
/// when a coast is within the tap radius.
