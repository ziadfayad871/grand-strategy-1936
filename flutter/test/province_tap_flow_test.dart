import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/ui/cards.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

/// The province tap flow he walked through: your own province opens your
/// country on the left, someone else's puts the action bar along the bottom,
/// and MORE opens the scrolling province panel.
void main() {
  late GameBridge bridge;
  late GameController controller;

  setUpAll(() async {
    await loadArabicFont();
  });

  Future<void> boot(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    bridge = GameBridge(File('assets/maps/world-2026.gsmap').readAsBytesSync());
    controller = GameController(bridge)..startCampaign('EGY');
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
  }

  int ownProvince() {
    final sim = bridge.simulation!;
    final int me = sim.world.playerNation;
    return sim.world.provinces.firstWhere((p) => p.controller == me).id;
  }

  int foreignProvince() {
    final sim = bridge.simulation!;
    final int me = sim.world.playerNation;
    return sim.world.provinces
        .firstWhere((p) => p.owner != me && p.owner != 0)
        .id;
  }

  testWidgets('my own province opens my country, not the action bar', (tester) async {
    await boot(tester);
    controller.tapProvince(ownProvince());
    await tester.pump();
    expect(controller.actionBarOpen, isFalse);
    expect(controller.countryCard, isNotNull);
    expect(find.byType(CountryCard), findsOneWidget);
    expect(find.byType(ProvinceActionBar), findsNothing);
  });

  testWidgets('a foreign province shows the bar and the owner with its cores', (tester) async {
    await boot(tester);
    controller.tapProvince(foreignProvince());
    await tester.pump();
    expect(controller.actionBarOpen, isTrue);
    expect(controller.countryCard, isNull);
    expect(find.byType(ProvinceActionBar), findsOneWidget);
    for (final String label in <String>['تحريك', 'تجنيد', 'المزيد', 'تنقل إلى', 'إبادة']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_province_action_bar_ar.png'),
    );
  });

  testWidgets('MORE opens the scrolling province panel, bar still there', (tester) async {
    await boot(tester);
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    player.treasury = 500000;
    controller.tapProvince(ownProvince());
    controller.actionBarOpen = true;
    controller.openOrders();
    expect(controller.provinceIsMine, isTrue, reason: 'own province');
    expect(controller.player, isNotNull);
    await tester.pump();
    expect(find.byType(ProvinceOrdersSheet), findsOneWidget);
    expect(find.byType(ProvinceActionBar), findsOneWidget);
    for (final String section in <String>['مباني', 'مراسيم', 'الجيش', 'المحافظة']) {
      expect(
        find.descendant(
          of: find.byType(ProvinceOrdersSheet),
          matching: find.text(section),
        ),
        findsWidgets,
        reason: section,
      );
    }
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_province_orders_ar.png'),
    );
  });

  testWidgets('RECRUIT shows the conscript row and the order in progress', (tester) async {
    await boot(tester);
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    player.treasury = 500000;
    player.manpower = 500000;
    controller.tapProvince(ownProvince());
    controller.openRecruit();
    await tester.pump();
    expect(find.byType(RecruitSheet), findsOneWidget);
    controller.orderRecruit(100);
    await tester.pump();
    final order = controller.provinceCard!['recruitOrder'] as Map<String, dynamic>;
    expect(order['target'], 100);
    expect(order['turnsLeft'], greaterThan(0));
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_recruit_order_ar.png'),
    );
  });
}
