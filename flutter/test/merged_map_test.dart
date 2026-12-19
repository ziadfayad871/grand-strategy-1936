// Renders the merged (hand-drawn-style) map set so it can be looked at before
// it goes anywhere. Writes a world view and a Mediterranean view to /downloads.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/map_format.dart';
import 'package:imperium/src/map/map_painter.dart';
import 'package:imperium/src/map/map_style.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const Size logical = Size(800, 360);

  Future<void> loadArabicFont() async {
    final Uint8List bytes = File('assets/fonts/Cairo.ttf').readAsBytesSync();
    for (final String family in <String>['Cairo', 'Roboto']) {
      final FontLoader loader = FontLoader(family)
        ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }

  late ProvinceMap map;
  late MapPalette palette;
  late ProvincePathCache paths;
  late CountryOutlineCache outlines;

  setUpAll(() async {
    await loadArabicFont();
    map = MapFormat.read(File('assets/maps/world-2026.gsmap').readAsBytesSync());
    palette = MapPalette(map);
    paths = ProvincePathCache(map);
    paths.warmAll();
    outlines = CountryOutlineCache(map);
  });

  Future<void> render(
    WidgetTester tester,
    double scale,
    double lon,
    double lat,
    String file,
  ) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final MapViewport view = MapViewport()
      ..viewport = logical
      ..scale = scale;
    view.centreOn(view.project(lon, lat, map));
    view.clampToViewport();
    final MapPainter painter = MapPainter(
      map: map,
      palette: palette,
      view: view,
      rasterBase: null,
      selectedProvince: -1,
      pathOf: paths.pathOf,
      outlines: outlines,
      labels: MapLabelCache(),
      style: MapStyle.highContrast(map, latin: true),
    );
    final GlobalKey key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: key,
            child: CustomPaint(size: logical, painter: painter),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    final RenderRepaintBoundary boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('/downloads/$file').writeAsBytesSync(png!.buffer.asUint8List());
    });
    expect(File('/downloads/$file').lengthSync(), greaterThan(10000));
  }

  testWidgets('the play map: the world', (WidgetTester tester) async {
    await render(tester, 1.05, 15.0, 22.0, 'merged_world.png');
  });

  testWidgets('the play map: the whole world at once', (WidgetTester tester) async {
    final MapViewport fit = MapViewport()..viewport = logical;
    await render(tester, fit.fitScale, 0, 12, 'merged_world_fit.png');
  });

  testWidgets('the play map: the Middle East with province names', (WidgetTester tester) async {
    await render(tester, 1.9, 36.0, 30.0, 'merged_mena.png');
  });

  testWidgets('the play map: the Mediterranean', (WidgetTester tester) async {
    await render(tester, 2.4, 26.0, 33.0, 'merged_med.png');
  });

  test('the play map keeps the real divisions but loses the specks and the detail', () {
    final ProvinceMap real =
        MapFormat.read(File('assets/maps/world-2026.gsmap').readAsBytesSync());
    // Same level as the reference (real first-level divisions), with the specks
    // folded in and the coastlines thinned, so fewer provinces and far fewer
    // outline points than the raw geodata.
    expect(map.provinces.length, lessThan(real.provinces.length));
    expect(map.provinces.length, greaterThan(900));
    expect(map.provinces.length, lessThan(2500));
    int points = 0;
    int realPoints = 0;
    for (final province in map.provinces) {
      points += province.points.length ~/ 2;
    }
    for (final province in real.provinces) {
      realPoints += province.points.length ~/ 2;
    }
    expect(points, lessThan(realPoints ~/ 2));
    // every province still has ground under it and neighbours to fight over
    for (final province in map.provinces) {
      expect(province.ringStart.length, greaterThan(0));
      expect(province.points.length, greaterThanOrEqualTo(6));
    }
    // Islands have no land neighbour and that is correct; nothing inland should
    // be cut off from the map.
    int isolatedInland = 0;
    for (int i = 0; i < map.provinceCount; i++) {
      if (map.neighborCount(i) == 0 && !map.provinces[i].isCoastal) isolatedInland++;
    }
    // Kiribati and Fiji are island groups whose islands carry no coast flag in
    // the source, so a handful read as inland; nothing else may be cut off.
    expect(isolatedInland, lessThanOrEqualTo(5),
        reason: 'only island groups may stand alone');
  });
}
