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
  testWidgets('the province card reads in Arabic, religion included', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');
    controller.tapProvince(2115);

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();

    expect(find.byType(ProvinceCard), findsOneWidget);
    expect(find.textContaining('مسلمون'), findsOneWidget);
    expect(find.textContaining('Muslims'), findsNothing);
    // the box carries the actions now that the bottom strip does not repeat them
    expect(find.text('جنّد جيش'), findsOneWidget);
    expect(find.text('ابنِ'), findsOneWidget);
    expect(find.text('البلد'), findsOneWidget);

    // Every word on the card is Arabic, bar the nation tags, which are tags.
    final List<String> latin = <String>[];
    for (final Element element in find.byType(Text).evaluate()) {
      final String value = (element.widget as Text).data ?? '';
      for (final RegExpMatch match in RegExp(r'[A-Za-z]{4,}').allMatches(value)) {
        latin.add(match.group(0)!);
      }
    }
    expect(latin, isEmpty, reason: 'English words left on the card: $latin');
  });
}
