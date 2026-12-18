// A picture of the map screen with a real font, so the layout can be looked at
// instead of guessed. Run with: flutter test --update-goldens test/golden_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/map/map_canvas.dart';
import 'package:imperium/src/map/map_view.dart';
import 'package:imperium/src/map/palette.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/menu.dart';
import 'package:imperium/src/ui/screens.dart';

Future<void> loadArabicFont() async {
  final Uint8List bytes = File('assets/fonts/Cairo.ttf').readAsBytesSync();
  for (final String family in <String>['Cairo', 'Roboto']) {
    final FontLoader loader = FontLoader(family)
      ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
  // The icon font the app actually ships, so the goldens show real icons
  // instead of the empty boxes the test host draws without it.
  final String root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final File icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final Uint8List iconBytes = icons.readAsBytesSync();
    final FontLoader loader = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
    await loader.load();
  }
}

void main() {
  testWidgets('map screen with a province card, in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');

    // A governorate near the middle of the map, so the card has real content.
    controller.tapProvince(2115);

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/map_screen_ar.png'),
    );
  });

  testWidgets('a panel sheet renders the engine payload', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.openPanel('politics', 'الحكم');

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/panel_politics_ar.png'),
    );
  });

  testWidgets('the diplomacy screen lists nations with their orders', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.coach.skip();
    controller.openPanel('diplomacy', 'العلاقات');

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/diplomacy_ar.png'),
    );
  });

  testWidgets('the economy screen, in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.openGroup('economy', kGroups['economy']!);

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/group_economy_ar.png'),
    );
  });

  testWidgets('the politics screen, in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.openGroup('politics', kGroups['politics']!);

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/group_politics_ar.png'),
    );
  });


  testWidgets('the campaign record screen, in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.openGroup('record', kGroups['record']!);

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/group_record_ar.png'),
    );
  });

  // A phone in landscape: 800x360 is what the game actually has on a handset.
  testWidgets('the economy screen on a phone, in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.openGroup('economy', kGroups['economy']!);

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_economy_ar.png'),
    );
  });

  testWidgets('a province card and the coach on a phone, in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.coach.start();
    controller.tapProvince(2115);

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_province_coach_ar.png'),
    );
  });

  testWidgets('the research panel on a phone, in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.openPanel('research', 'البحث');

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_research_ar.png'),
    );
  });

  // The three zoom levels the map has to read at: the world with country names,
  // the middle with both, and a governorate up close with its own name.
  Future<MapCanvasState> pumpMapAt(WidgetTester tester, double scale) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();
    final ProvinceMap map = await GameAssets.loadMap('2026');
    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: Scaffold(body: MapCanvas(map: map, palette: MapPalette(map))),
    ));
    await tester.pump();
    final MapCanvasState state = tester.state<MapCanvasState>(find.byType(MapCanvas));
    state.setState(() {
      state.view.scale = scale;
      state.view.centreOn(state.view.project(31.235, 30.045, map));
      state.view.clampToViewport();
    });
    await tester.pump();
    await tester.pump();
    return state;
  }

  testWidgets('the map at world zoom, with country names', (WidgetTester tester) async {
    await pumpMapAt(tester, 0.72);
    await expectLater(
      find.byType(MapCanvas),
      matchesGoldenFile('goldens/map_world_zoom_ar.png'),
    );
  });

  testWidgets('the map with province names showing', (WidgetTester tester) async {
    await pumpMapAt(tester, 2.6);
    await expectLater(
      find.byType(MapCanvas),
      matchesGoldenFile('goldens/map_province_names_ar.png'),
    );
  });

  testWidgets('the map up close on one governorate', (WidgetTester tester) async {
    await pumpMapAt(tester, 9.0);
    await expectLater(
      find.byType(MapCanvas),
      matchesGoldenFile('goldens/map_close_zoom_ar.png'),
    );
  });
}
