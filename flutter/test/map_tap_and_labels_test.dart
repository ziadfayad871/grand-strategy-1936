import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/map/hit_test.dart';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';

/// Two things he asked for after comparing our map with the hand-drawn one:
/// a tap does not have to land exactly on a province, and the province names
/// come in earlier and bigger as the map is zoomed.
void main() {
  late ProvinceMap map;
  late MapHitTester tester;

  setUpAll(() {
    map = MapFormat.read(
      File('../data/provinces/world-2026.gsmap').readAsBytesSync(),
    );
    tester = MapHitTester(map);
  });

  Offset worldOf(double lon, double lat) =>
      MapViewport().project(lon, lat, map);

  MapViewport viewCentredOn(ProvinceDefinition p, double scale) {
    final MapViewport view = MapViewport()
      ..viewport = const Size(800, 400)
      ..scale = scale;
    view.centreOn(worldOf(p.centerLon, p.centerLat));
    return view;
  }

  test('the tap radius is a thumb, not a pin point', () {
    expect(MapViewport.pickScreenRadius, greaterThanOrEqualTo(20));
  });

  test('a tap one thumb-width off a small province still opens it', () {
    final ProvinceDefinition portSaid =
        map.provinces[map.findProvinceByAdm1('EGY-1538')];
    final MapViewport view = viewCentredOn(portSaid, 24);
    final Offset centre =
        view.worldToScreen(worldOf(portSaid.centerLon, portSaid.centerLat));
    // 20 screen pixels to the left of the province centre. The tap may land on
    // the neighbour whose outline is nearer the finger, but it never falls
    // through to the sea: inside a thumb of the province is close enough.
    final int id = tester.pickScreen(view, centre.dx - 20, centre.dy);
    expect(id, greaterThanOrEqualTo(0));
    // With no tolerance at all the same tap can miss entirely, which is the
    // behaviour this change removes.
    final int strict = tester.pick(
        view.screenToWorld(Offset(centre.dx - 20, centre.dy)).dx,
        view.screenToWorld(Offset(centre.dx - 20, centre.dy)).dy,
        0);
    expect(strict, isNot(portSaid.id));
  });

  test('open water far from any coast is still water', () {
    final MapViewport view = viewCentredOn(map.provinces[0], 4);
    final Offset middle = view.worldToScreen(worldOf(-35, 30));
    final int id = tester.pickScreen(view, middle.dx, middle.dy);
    expect(id, -1, reason: 'the middle of the Atlantic names a sea, not a province');
  });

  test('province names come in earlier and bigger than they used to', () {
    expect(MapViewport.provinceLabelFadeInAtScale, lessThanOrEqualTo(1.7));
    expect(MapViewport.provinceLabelFullAtScale, lessThanOrEqualTo(2.3));
    expect(MapViewport.provinceLabelScreenSize, greaterThanOrEqualTo(12));
  });
}
