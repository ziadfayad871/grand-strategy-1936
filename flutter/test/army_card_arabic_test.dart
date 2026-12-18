// The army card is the card a player opens most. Nothing on it may read in
// English: the engine composes its five lines and four buttons in English, the
// card says them in Arabic.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart' show GameBridge, Json;
import 'package:imperium/src/ui/cards.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

void main() {
  testWidgets('the army card reads in Arabic', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
    final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
    await controller.loadEra('2026');
    controller.startCampaign('EGY');

    final Json mine = controller.armies.firstWhere((Json army) => army['mine'] == true);
    controller.selectArmy((mine['id'] as num).toInt());

    await tester.pumpWidget(MaterialApp(
      theme: ImperiumTheme.build(),
      debugShowCheckedModeBanner: false,
      home: MapScreen(controller: controller),
    ));
    await tester.pump();

    expect(find.byType(ArmyCard), findsOneWidget);
    expect(find.textContaining('جيش مصر'), findsOneWidget);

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
