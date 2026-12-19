import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/map/sea_zones.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

/// The two frames the release is judged on: the world, and a province open, both
/// at the phone's own size.
void main() {
  testWidgets('world and province renders at the phone size', (tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await loadArabicFont();
    SeaZoneShapes.loadFromJson(
        File('assets/maps/sea-zones.json').readAsStringSync());
    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller =
        GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.coach.skip();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ImperiumTheme.build(),
      home: ListenableBuilder(
        listenable: controller,
        builder: (_, _) => MapScreen(controller: controller),
      ),
    ));
    await tester.pump();

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/final_world.png'),
    );

    final int foreign = controller.map.provinces.indexWhere(
      (p) => controller.map.nations[p.nationId].tag == 'ITA',
    );
    controller.tapProvince(foreign);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/final_province.png'),
    );
  });
}
