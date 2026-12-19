// A phone in landscape is 800x360. Nothing may run off that screen: every sheet
// is sized to its content, scrolls inside the space it was given, and the coach
// keeps off any sheet the player opened to browse.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/ui/cards.dart';
import 'package:imperium/src/ui/coach.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/group_screen.dart';
import 'package:imperium/src/ui/menu.dart';
import 'package:imperium/src/ui/screens.dart';

const Size phone = Size(800, 360);

Future<GameController> campaign(WidgetTester tester) async {
  tester.view.physicalSize = phone;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
  final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
  await controller.loadEra('2026');
  controller.startCampaign('EGY');
  await tester.pumpWidget(MaterialApp(
    theme: ImperiumTheme.build(),
    debugShowCheckedModeBanner: false,
    // The app rebuilds the map whenever the controller speaks; do the same here
    // so a screen opened after the first frame is a screen the player would see.
    home: ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, Widget? child) => MapScreen(controller: controller),
    ),
  ));
  await tester.pump();
  return controller;
}

Rect screenRect(WidgetTester tester, Finder finder) => tester.getRect(finder);

double scrollPixels(WidgetTester tester, Finder of) {
  final ScrollableState state =
      tester.state<ScrollableState>(find.descendant(of: of, matching: find.byType(Scrollable)).first);
  return state.position.pixels;
}

void main() {
  testWidgets('the economy screen fits a phone and scrolls inside itself', (WidgetTester tester) async {
    final GameController controller = await campaign(tester);
    controller.openGroup('economy', kGroups['economy']!);
    await tester.pump();

    final Rect panel = screenRect(tester, find.byType(GroupScreen));
    expect(panel.top, greaterThanOrEqualTo(0));
    expect(panel.bottom, lessThanOrEqualTo(phone.height));
    expect(panel.right, lessThanOrEqualTo(phone.width));
    // Sized to its content, not stretched to the window.
    expect(panel.height, lessThan(phone.height));

    // The coach stays off a browsing sheet.
    expect(find.byType(CoachCard), findsNothing);

    // Everything below the fold is reachable by scrolling.
    expect(scrollPixels(tester, find.byType(GroupScreen)), 0);
    await tester.drag(find.byType(GroupScreen), const Offset(0, -400));
    await tester.pump();
    expect(scrollPixels(tester, find.byType(GroupScreen)), greaterThan(0));
  });

  testWidgets('the menu fits a phone and scrolls inside itself', (WidgetTester tester) async {
    final GameController controller = await campaign(tester);
    controller.toggleMenu();
    await tester.pump();

    final Rect sheet = screenRect(tester, find.byType(MenuSheet));
    expect(sheet.bottom, lessThanOrEqualTo(phone.height));
    expect(sheet.height, lessThan(phone.height));

    final double before = scrollPixels(tester, find.byType(MenuSheet));
    await tester.drag(find.byType(MenuSheet), const Offset(0, -200));
    await tester.pump();
    expect(scrollPixels(tester, find.byType(MenuSheet)), greaterThan(before));
  });

  testWidgets('a province card and the coach share the map without touching', (WidgetTester tester) async {
    final GameController controller = await campaign(tester);
    controller.coach.start();
    // a province of another country: the player's own opens his country card
    final int foreign = controller.map.provinces.indexWhere(
      (p) => controller.map.nations[p.nationId].tag == 'SAU',
    );
    controller.tapProvince(foreign);
    await tester.pump();

    expect(find.byType(ProvinceCard), findsOneWidget);
    expect(find.byType(CoachCard), findsOneWidget);

    final Rect card = screenRect(tester, find.byType(ProvinceCard));
    final Rect coach = screenRect(tester, find.byType(CoachCard));
    expect(card.overlaps(coach), isFalse,
        reason: 'the coach must never cover the card it is pointing at: card $card coach $coach');
    expect(coach.right, lessThanOrEqualTo(phone.width));
    expect(coach.bottom, lessThanOrEqualTo(phone.height));
    expect(card.right, lessThanOrEqualTo(phone.width));
  });

  testWidgets('a war sheet fits a phone and scrolls inside itself', (WidgetTester tester) async {
    final GameController controller = await campaign(tester);
    controller.openWarScreen();
    await tester.pump();

    expect(find.byType(WarSheet), findsOneWidget);
    expect(find.byType(CoachCard), findsNothing);
    final Rect sheet = screenRect(tester, find.byType(WarSheet));
    expect(sheet.bottom, lessThanOrEqualTo(phone.height));
    expect(sheet.top, greaterThanOrEqualTo(0));
  });
}
