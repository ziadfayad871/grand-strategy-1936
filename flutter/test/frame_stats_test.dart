import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/ui/frame_stats.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

void main() {
  test('the counter keeps the average and the worst of the last frames', () {
    final FrameStats stats = FrameStats.instance..setEnabled(true);
    stats.setEnabled(false);
    stats.setEnabled(true);
    for (final int ms in <int>[10, 20, 30, 8]) {
      stats.record(Duration(microseconds: ms * 1000));
    }
    expect(stats.averageMs, closeTo(17.0, 0.001));
    expect(stats.worstMs, 30);
    expect(stats.line(true), contains('17.0'));
    stats.setEnabled(false);
    expect(stats.samples, 0);
  });

  testWidgets('the map shows the frame line once the version line is tapped', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 360));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await loadArabicFont();
    final GameBridge bridge = GameBridge(
      File('assets/maps/world-2026.gsmap').readAsBytesSync(),
    );
    final GameController controller = GameController(bridge)
      ..startCampaign('EGY');
    controller.coach.skip();
    FrameStats.instance.setEnabled(true);
    for (final int ms in <int>[14, 22, 31, 12, 19]) {
      FrameStats.instance.record(Duration(microseconds: ms * 1000));
    }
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
    expect(find.textContaining('الإطار'), findsOneWidget);
    await expectLater(
      find.byType(MapScreen),
      matchesGoldenFile('goldens/phone_frame_stats_ar.png'),
    );
    FrameStats.instance.setEnabled(false);
  });
}
