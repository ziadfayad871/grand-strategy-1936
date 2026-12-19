// Tapping every part of the map: land selects the province under the finger,
// water selects the sea zone under the finger, even right next to a coast.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/map_canvas.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/map/sea_zones.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a sea tap next to the coast opens the sea, not the nearest province',
      (WidgetTester tester) async {
    SeaZoneShapes.loadFromJson(File('assets/maps/sea-zones.json').readAsStringSync());
    final ProvinceMap map = await tester.runAsync(() => GameAssets.loadMap('2026')) ?? (throw StateError('map'));
    int? provinceTapped;
    double? seaLon;
    double? seaLat;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 800,
          height: 400,
          child: MapCanvas(
            map: map,
            palette: MapPalette(map),
            onProvinceTap: (int id) => provinceTapped = id,
            onSeaTap: (double lon, double lat) {
              seaLon = lon;
              seaLat = lat;
            },
          ),
        ),
      ),
    ));
    await tester.pump();
    final MapCanvasState state = tester.state<MapCanvasState>(find.byType(MapCanvas));

    Future<void> tapAt(double lon, double lat) async {
      provinceTapped = null;
      seaLon = null;
      seaLat = null;
      final Offset world = state.view.project(lon, lat, map);
      await tester.tapAt(state.view.worldToScreen(world));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    // Province zoom over the Nile Delta and the Mediterranean.
    state.setState(() {
      state.view.scale = 12;
      state.view.centreOn(state.view.project(31.8, 31.3, map));
      state.view.clampToViewport();
    });
    await tester.pump();

    // Open water just off Damietta / Port Said: inside the sea zone and well
    // within the old 22 px nearest-land radius. It must open the sea.
    for (final List<double> sea in <List<double>>[
      <double>[31.9, 31.65],
      <double>[32.6, 31.45],
      <double>[33.1, 31.5],
    ]) {
      await tapAt(sea[0], sea[1]);
      expect(provinceTapped, isNull, reason: 'sea at ${sea[0]},${sea[1]} must not pick land');
      expect(seaLon, isNotNull, reason: 'sea at ${sea[0]},${sea[1]} opens the sea card');
    }

    // Land right on the coast: the land polygon still wins exactly where it is.
    final int damietta = map.provinces.indexWhere((p) => p.name == 'Damietta');
    final p = map.provinces[damietta];
    await tapAt(p.centerLon, p.centerLat);
    expect(provinceTapped, damietta);
    expect(seaLon, isNull);

    // At world zoom too: a click on the Mediterranean near Egypt opens the sea.
    state.setState(() {
      state.view.scale = 0.5;
      state.view.centreOn(state.view.project(31.0, 29.0, map));
      state.view.clampToViewport();
    });
    await tester.pump();
    await tapAt(33.0, 32.2);
    expect(provinceTapped, isNull);
    expect(seaLon, isNotNull);

    // A click on the Nile Delta land at world zoom selects a province.
    final int cairo = map.provinces.indexWhere((p) => p.name == 'Cairo');
    await tapAt(map.provinces[cairo].centerLon, map.provinces[cairo].centerLat);
    expect(provinceTapped, cairo);
  });
}
