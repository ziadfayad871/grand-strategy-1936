import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/map/map_canvas.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/ui/cards.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';
import 'package:imperium/src/ui/strings.dart';

import 'golden_test.dart' show loadArabicFont;

void main() {
  testWidgets(
    'province buttons recruit, start construction, and order a march directly',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await loadArabicFont();
      final bridge = GameBridge(
        File('assets/maps/world-2026.gsmap').readAsBytesSync(),
      );
      final controller = GameController(bridge)..startCampaign('EGY');
      final sim = bridge.simulation!;
      final nation = sim.world.nation(sim.world.playerNation)!;
      final map = sim.map;
      final source = map.provinces.indexWhere(
        (p) => p.nationId == nation.id && p.name == 'Matrouh',
      );
      expect(source, isNonNegative);
      final destination = Iterable<int>.generate(map.neighborCount(source))
          .map((int i) => map.neighborAt(source, i))
          .firstWhere((int i) => map.provinces[i].nationId == nation.id);
      controller.coach.skip();
      controller.tapProvince(source);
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
      final canvas = find.byType(MapCanvas);
      final state = tester.state<MapCanvasState>(canvas);
      final a = map.provinces[source];
      final b = map.provinces[destination];
      final sourcePoint = state.view.project(a.centerLon, a.centerLat, map);
      final destinationPoint = state.view.project(
        b.centerLon,
        b.centerLat,
        map,
      );
      final delta = destinationPoint - sourcePoint;
      state.setState(() {
        state.view.scale = math.min(280 / delta.dx.abs(), 160 / delta.dy.abs());
        state.view.centreOn((sourcePoint + destinationPoint) / 2);
        state.view.x -= 82;
        state.view.clampToViewport();
      });
      await tester.pump();
      Finder button(String text) => find.descendant(
        of: find.byType(ProvinceCard),
        matching: find.text(text),
      );
      final L ar = L(true);
      expect(find.textContaining('مصنع 70'), findsOneWidget);
      await expectLater(
        find.byType(MapScreen),
        matchesGoldenFile('goldens/phone_province_economy_ar.png'),
      );
      final int before = sim.world.armies.length;
      await tester.tap(button(ar.recruit));
      await tester.pump();
      expect(sim.world.armies.length, before + 1);
      final int army = controller.selectedArmy;
      expect(sim.world.armyById(army)!.provinceId, source);
      expect(tester.widget<MapCanvas>(canvas).highlightedArmy, army);

      await tester.tap(button(ar.build));
      await tester.pump();
      expect(
        sim.world.provinces[source].building,
        BuildingKind.civilianFactory,
      );
      expect(tester.widget<MapCanvas>(canvas).constructionProvince, source);
      expect(
        controller.canBuildHere,
        isFalse,
        reason: 'no silent replacement of the building',
      );
      await expectLater(
        find.byType(MapScreen),
        matchesGoldenFile('goldens/phone_quick_build_ar.png'),
      );

      await tester.tapAt(
        tester.getTopLeft(canvas) + state.view.worldToScreen(destinationPoint),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(controller.selectedProvince, destination);
      expect(controller.selectedArmy, army);
      await tester.tap(button(ar.move));
      await tester.pump();
      expect(sim.world.armyById(army)!.moveTarget, destination);
      expect(tester.widget<MapCanvas>(canvas).marchTarget, destination);
      expect(find.byType(Dialog), findsNothing);
      await expectLater(
        find.byType(MapScreen),
        matchesGoldenFile('goldens/phone_quick_march_ar.png'),
      );
    },
  );
}
