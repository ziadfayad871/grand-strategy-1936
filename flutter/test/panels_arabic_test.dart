// The research and covert panels are the last two that render through the
// generic sheet. Their payload carries Arabic twins (nameArabic, effectArabic,
// categoryArabic, needsArabic); the sheet shows the twin and never the English
// field beside it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart' show GameBridge;
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

void main() {
  for (final List<String> panel in <List<String>>[
    <String>['research', 'البحث'],
    <String>['covert', 'الحرب الخفية'],
  ]) {
    testWidgets('the ${panel[0]} panel reads in Arabic', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ByteData mapBytes = await rootBundle.load('assets/maps/world-2026.gsmap');
      final GameController controller = GameController(GameBridge(mapBytes.buffer.asUint8List()));
      await controller.loadEra('2026');
      controller.startCampaign('EGY');
      controller.openPanel(panel[0], panel[1]);

      await tester.pumpWidget(MaterialApp(
        theme: ImperiumTheme.build(),
        debugShowCheckedModeBanner: false,
        home: MapScreen(controller: controller),
      ));
      await tester.pump();

      final List<String> latin = <String>[];
      for (final Element element in find.byType(Text).evaluate()) {
        final String value = (element.widget as Text).data ?? '';
        for (final RegExpMatch match in RegExp(r'[A-Za-z]{4,}').allMatches(value)) {
          latin.add(match.group(0)!);
        }
      }
      expect(latin, isEmpty, reason: 'English words left in the ${panel[0]} panel: $latin');
    });
  }
}
