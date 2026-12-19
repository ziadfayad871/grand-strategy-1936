import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/map/sea_zones.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

/// The world at the phone's own size: the sea provinces must read as divided
/// even with nothing open.
void main() {
  testWidgets('the world view shows the sea provinces', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadArabicFont();
    SeaZoneShapes.loadFromJson(
      File('assets/maps/sea-zones.json').readAsStringSync(),
    );
    final GameBridge bridge = GameBridge(
      File('assets/maps/world-2026.gsmap').readAsBytesSync(),
    );
    final GameController controller = GameController(bridge)
      ..startCampaign('EGY');
    controller.coach.skip();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ImperiumTheme.build(),
        home: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => MapScreen(controller: controller),
        ),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/sea_world_ar.png'),
    );
  });
}
