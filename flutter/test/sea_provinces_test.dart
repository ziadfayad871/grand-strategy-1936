import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/map/sea_zones.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

/// The water drawn by the app's own painter: one flat sea colour, a hairline
/// between sea provinces, and the sea the player opened lifted out of it.
void main() {
  testWidgets('the map draws the sea provinces and lifts the open one', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadArabicFont();
    SeaZoneShapes.loadFromJson(File('assets/maps/sea-zones.json').readAsStringSync());
    final GameBridge bridge =
        GameBridge(File('assets/maps/world-2026.gsmap').readAsBytesSync());
    final GameController controller = GameController(bridge)..startCampaign('EGY');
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
    // the water is polygons now: this point is inside a sea province
    controller.tapSea(18, 35);
    await tester.pump();
    expect(controller.selectedSea, greaterThanOrEqualTo(0));
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/sea_provinces_ar.png'),
    );
  });
}
