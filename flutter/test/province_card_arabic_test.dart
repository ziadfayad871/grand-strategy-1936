// The province card is the first thing a player opens. Nothing on it may read in
// English: the engine names religions and buildings in English, the card does not.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/ui/cards.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

void main() {
  testWidgets('the province card reads in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller =
        GameController(GameBridge(mapBytes.buffer.asUint8List()));
    controller.startCampaign('EGY');
    controller.coach.skip();
    // a province of another country: the player's own opens his country card
    final int foreign = controller.map.provinces.indexWhere(
      (p) => controller.map.nations[p.nationId].tag == 'SAU',
    );
    expect(foreign, isNonNegative);
    controller.tapProvince(foreign);

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();

    expect(find.byType(ProvinceCard), findsOneWidget);
    expect(find.byType(CountryCard), findsNothing);
    expect(find.text('جنّد جيش'), findsOneWidget);
    expect(find.text('ابنِ'), findsOneWidget);
    expect(find.text('البلد'), findsOneWidget);

    // Every word on the card is Arabic, bar the nation tags, which are tags,
    // and the province's own map name, which stays Latin the way the map is.
    final String mapName = controller.map.provinces[foreign].name;
    final List<String> latin = <String>[];
    for (final Element element in find.byType(Text).evaluate()) {
      final String? data = (element.widget as Text).data;
      if (data == null) continue;
      if (RegExp(r'^[A-Z]{3}$').hasMatch(data.trim())) continue; // SAU, EGY
      if (data.trim() == mapName) continue;
      if (RegExp(r'^[0-9/]+$').hasMatch(data.trim())) continue;
      if (RegExp(r'[A-Za-z]{2,}').hasMatch(data)) latin.add(data);
    }
    expect(latin, isEmpty, reason: 'English on the card: $latin');
  });
}
