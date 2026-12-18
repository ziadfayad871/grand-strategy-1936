// The gallery: four map designs drawn by the real renderer, at his phone
// viewport (800x360 logical, dpr 2), the same view and the same zoom, so they
// can be compared frame for frame. Each design is written to /downloads as a
// 1600x720 PNG. Run with:
//   flutter test test/map_gallery_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/map_painter.dart';
import 'package:imperium/src/map/map_style.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // One view for all four: the eastern Mediterranean and the Gulf, close enough
  // that provinces are shapes and far enough that whole countries are in frame.
  const double galleryScale = 2.0;
  const double centreLon = 33.0;
  const double centreLat = 29.0;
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
    map = await GameAssets.loadMap('2026');
    palette = MapPalette(map);
    paths = ProvincePathCache(map);
    paths.warmAll();
    outlines = CountryOutlineCache(map);
  });

  Future<void> renderStyle(WidgetTester tester, MapStyle style, String file) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final MapViewport view = MapViewport()
      ..viewport = logical
      ..scale = galleryScale;
    view.centreOn(view.project(centreLon, centreLat, map));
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
      style: style,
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
    // toImage needs the real event loop, not the fake one a widget test runs on
    await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('/downloads/$file').writeAsBytesSync(png!.buffer.asUint8List());
    });
    expect(File('/downloads/$file').lengthSync(), greaterThan(10000));
  }

  testWidgets('design 1: aoc classic', (WidgetTester tester) async {
    await renderStyle(tester, MapStyle.aocClassic(map), 'gallery_1_aoc_classic.png');
  });

  testWidgets('design 2: aoc with province names', (WidgetTester tester) async {
    await renderStyle(tester, MapStyle.aocWithProvinces(map), 'gallery_2_aoc_province_names.png');
  });

  testWidgets('design 3: crisp paper', (WidgetTester tester) async {
    await renderStyle(tester, MapStyle.crispPaper(map), 'gallery_3_crisp_paper.png');
  });

  testWidgets('design 4: high contrast', (WidgetTester tester) async {
    // the one he picked, in the script it ships in: Latin names on an Arabic interface
    await renderStyle(tester, MapStyle.highContrast(map, latin: true), 'gallery_4_high_contrast.png');
  });
}
