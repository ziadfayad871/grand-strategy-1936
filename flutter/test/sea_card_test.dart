import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/ui/cards.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/map/sea_zones.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

void main() {
  testWidgets('tapping the water opens the sea, with its name and its ports', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadArabicFont();
    SeaZoneShapes.loadFromJson(
        File('assets/maps/sea-zones.json').readAsStringSync());
    final GameBridge bridge = GameBridge(
      File('assets/maps/world-2026.gsmap').readAsBytesSync(),
    );
    final GameController controller = GameController(bridge)
      ..startCampaign('EGY');
    controller.coach.skip();
    controller.tapSea(18, 35);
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
    expect(find.byType(SeaCard), findsOneWidget);
    // the card leads with the sea province that was opened, and names the water
    // and the ocean under it
    final String province =
        SeaZoneShapes.loaded!.nameArabicOf(controller.selectedSea)!;
    expect(province, isNotEmpty);
    expect(find.text(province), findsOneWidget);
    expect(find.textContaining('البحر المتوسط'), findsOneWidget);
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_sea_card_ar.png'),
    );
  });
}
