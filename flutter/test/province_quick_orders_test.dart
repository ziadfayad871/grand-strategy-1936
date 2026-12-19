import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/politics/province_orders.dart';
import 'package:imperium/src/ui/cards.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

/// The province orders, taken from the screens he sees: your own province opens
/// your country, MORE holds the buildings and decrees, RECRUIT trains over
/// months, and a selected army marches where you tap.
void main() {
  testWidgets('building and recruiting from the province screens', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadArabicFont();
    final bridge = GameBridge(
      File('assets/maps/world-2026.gsmap').readAsBytesSync(),
    );
    final controller = GameController(bridge)..startCampaign('EGY');
    final sim = bridge.simulation!;
    final nation = sim.world.nation(sim.world.playerNation)!;
    nation.treasury = 500000;
    nation.manpower = 500000;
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
    await tester.pump();

    // His own province opens his country, not the province box.
    expect(find.byType(CountryCard), findsOneWidget);
    expect(find.byType(ProvinceCard), findsNothing);

    // MORE holds the buildings; the factory is one of them.
    controller.openOrders();
    await tester.pump();
    expect(find.byType(ProvinceOrdersSheet), findsOneWidget);
    await tester.ensureVisible(find.text('مصنع مدني').first);
    await tester.pump();
    await tester.tap(find.text('مصنع مدني').first);
    await tester.pump();
    expect(sim.world.provinces[source].building, BuildingKind.civilianFactory);

    // RECRUIT starts an order that takes months, then the army stands up.
    controller.openRecruit();
    await tester.pump();
    expect(find.byType(RecruitSheet), findsOneWidget);
    final int armiesBefore = sim.world.armies.length;
    await tester.tap(find.text('ابدأ التجنيد'));
    await tester.pump();
    expect(controller.provinceCard!['recruitOrder'], isNotNull);
    expect(sim.world.armies.length, armiesBefore, reason: 'not instant any more');
    for (int month = 0; month < 4; month++) {
      ProvinceOrders.monthly(sim);
    }
    controller.tapProvince(source);
    await tester.pump();
    expect(sim.world.armies.length, armiesBefore + 1);
    expect(sim.world.armies.last.provinceId, source);

    // The panel now shows the order finished, not a training bar.
    expect(controller.provinceCard!['recruitOrder'], isNull);
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_province_flow_ar.png'),
    );
  });
}
