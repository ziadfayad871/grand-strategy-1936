import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

void main() {
  testWidgets('the month report sits over the map and closes on tap', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadArabicFont();
    final GameBridge bridge = GameBridge(
      File('assets/maps/world-2026.gsmap').readAsBytesSync(),
    );
    final GameController controller = GameController(bridge)
      ..startCampaign('EGY');
    controller.coach.skip();
    // the three lines the engine actually wrote for Egypt in its first month
    controller.monthReport = <Json>[
      <String, dynamic>{'text': 'بوركينا فاسو أعلنت الحرب على توغو', 'kind': 4},
      <String, dynamic>{
        'text': 'معركة في باري: صوماليلاند بتهجم على الصومال، والخساير 1، وصوماليلاند احتلها',
        'kind': 14,
      },
      <String, dynamic>{
        'text': 'معركة في محافظة المفرق: قطاع غزة بتهجم على الأردن، والخساير 1، وقطاع غزة احتلها',
        'kind': 14,
      },
    ];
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
    expect(find.textContaining('معركة في باري'), findsOneWidget);
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_month_report_ar.png'),
    );
    await tester.tap(find.text('اقفل').first, warnIfMissed: false);
    await tester.pump();
    expect(find.textContaining('معركة في باري'), findsNothing);
  });
}
