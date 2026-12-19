// Real screenshots of the satellite map, drawn by the app's own MapCanvas and
// the app's own MapScreen widgets, with real Esri/Sentinel-2 tiles fetched over
// the network. Run explicitly with:
//   flutter test test/satellite_screenshots_test.dart --dart-define=SCREENSHOTS=true
// Files land in test/screenshots/.
//
// The test is skipped in a normal run so the suite stays offline and fast.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/map/map_canvas.dart';
import 'package:imperium/src/map/map_layers.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/map/satellite_terrain.dart';
import 'package:imperium/src/map/satellite_tiles.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

const bool kShoot = bool.fromEnvironment('SCREENSHOTS');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> loadFonts() async {
    final Uint8List bytes = File('assets/fonts/Cairo.ttf').readAsBytesSync();
    for (final String family in <String>['Cairo', 'Roboto']) {
      final FontLoader loader = FontLoader(family)
        ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
    final String root = Platform.environment['FLUTTER_ROOT'] ?? '';
    final File icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      final Uint8List iconBytes = icons.readAsBytesSync();
      final FontLoader loader = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
      await loader.load();
    }
  }

  /// Waits in real time until the tile queue is empty and nothing new arrived
  /// for a moment, or the timeout ends.
  Future<void> settleTiles(WidgetTester tester, {int steps = 120}) async {
    final SatelliteTileManager manager = SatelliteTileManager.instance;
    int quiet = 0;
    for (int i = 0; i < steps; i++) {
      // real wall-clock wait for the socket, then a pump so the fake-async
      // zone of the widget test delivers the tiles' completions
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 16));
      if (manager.pendingCount == 0) {
        quiet++;
        if (quiet >= 4) break;
      } else {
        quiet = 0;
      }
      // give the map a frame to ask for the next ring once the centre landed
      if (i == 8 || i == 30) await tester.pump(const Duration(milliseconds: 16));
    }
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> shoot(WidgetTester tester, GlobalKey key, String name) async {
    final RenderRepaintBoundary boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
      final Directory out = Directory('test/screenshots')..createSync(recursive: true);
      File('${out.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
    expect(File('test/screenshots/$name.png').lengthSync(), greaterThan(20000));
  }

  testWidgets('satellite screenshots at the test locations', (WidgetTester tester) async {
    if (!kShoot) return;
    HttpOverrides.global = null; // allow real tiles in a widget test
    SatelliteTileManager.instance.allowNetwork = true;
    SatelliteTileManager.instance.clearMemoryForTest();
    await tester.runAsync(() async {
      await SatelliteTerrain.ensureLoaded();
    });
    await loadFonts();
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final ProvinceMap map = await tester.runAsync(() => GameAssets.loadMap('2026')) ?? (throw StateError('map'));
    final MapPalette palette = MapPalette(map);

    Future<void> capture({
      required String file,
      required double lon,
      required double lat,
      required double scale,
      MapLayerSettings? layers,
      int tick = 0,
    }) async {
      if (layers != null) MapLayers.instance.update(layers);
      final GlobalKey key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        theme: ImperiumTheme.build(),
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 800,
                height: 360,
                child: MapCanvas(
                  map: map,
                  palette: palette,
                  initialScale: scale,
                  initialLon: lon,
                  initialLat: lat,
                  worldTick: tick,
                  latinNames: true,
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pump();
      await settleTiles(tester);
      await shoot(tester, key, file);
    }

    // 1. Global
    await capture(file: '01_global', lon: 15, lat: 20, scale: 0.34);
    // 2. Africa, satellite
    await capture(
      file: '02_africa',
      lon: 20,
      lat: 5,
      scale: 0.9,
      layers: const MapLayerSettings(political: true, countryBorders: true, provinceBorders: false),
    );
    // 3. Europe with terrain relief on
    await capture(
      file: '03_europe_relief',
      lon: 10,
      lat: 47,
      scale: 3.6,
      layers: const MapLayerSettings(political: true, terrain: true, provinceBorders: true),
    );
    // 4. Egypt: Nile, delta, Sinai, Red Sea
    await capture(
      file: '04_egypt',
      lon: 30.5,
      lat: 27.5,
      scale: 8.0,
      layers: const MapLayerSettings(political: true, provinceBorders: true),
    );
    // 5. Cairo close-up: city view
    await capture(
      file: '05_cairo',
      lon: 31.235,
      lat: 30.045,
      scale: 1100,
      layers: const MapLayerSettings(political: false, provinceBorders: true, labels: true),
    );
    // 6. Port Said and the Suez Canal mouth
    await capture(
      file: '06_port_said',
      lon: 32.30,
      lat: 31.20,
      scale: 700,
      layers: const MapLayerSettings(political: false, countryBorders: true, provinceBorders: true),
    );
    // 7. Political overlay over the satellite at country zoom
    await capture(
      file: '07_political_overlay',
      lon: 28,
      lat: 30,
      scale: 4.5,
      layers: const MapLayerSettings(political: true, provinceBorders: true, labels: true),
    );
    // 8. Day and night over the world at a real game time (21:00 UTC)
    await capture(
      file: '08_day_night',
      lon: 20,
      lat: 15,
      scale: 0.5,
      tick: 24 * 30 * 5 + 21,
      layers: const MapLayerSettings(dayNight: true, provinceBorders: false),
    );

    // 9. The real MapScreen with its controls, layer panel and readout.
    SatelliteTileManager.instance.clearMemoryForTest();
    MapLayers.instance.resetForTest();
    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.coach.skip();
    controller.tapProvince(2115);
    final GlobalKey screenKey = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: RepaintBoundary(key: screenKey, child: MapScreen(controller: controller)),
    ));
    await tester.pump();
    await settleTiles(tester);
    await shoot(tester, screenKey, '09_map_screen');
    // open the layer panel
    await tester.tap(find.text('طبقات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await shoot(tester, screenKey, '10_map_layers_panel');
  }, skip: !kShoot);
}
