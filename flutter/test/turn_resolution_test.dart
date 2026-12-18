import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/ui/game_controller.dart';
import 'package:imperium/src/ui/screens.dart';

import 'golden_test.dart' show loadArabicFont;

// Control completion so the pending UI can be tested without wall-clock races.
class _PendingTurnBridge extends GameBridge {
  _PendingTurnBridge(super.mapBytes);

  final Completer<Json> result = Completer<Json>();
  int requests = 0;

  @override
  Future<Json> advanceMonth() {
    requests++;
    return result.future;
  }
}

void main() {
  final Uint8List map = File('assets/maps/world-2026.gsmap').readAsBytesSync();

  test(
    'a manual turn resolves exactly one month and preserves the pause state',
    () async {
      final GameBridge bridge = GameBridge(map)..newGame('EGY', false, 1);
      final GameBridge reference = GameBridge(map)..newGame('EGY', false, 1);
      reference.simulation!.advanceTo(GameTime.ticksPerMonth, false);
      final Future<Json> turn = bridge.advanceMonth();
      expect(
        bridge.simulation!.world.tick,
        0,
        reason: 'pending turns leave the live world untouched',
      );
      final Json state = (await turn)['state'] as Json;
      expect(state['tick'], GameTime.ticksPerMonth);
      expect(state['simulated'], GameTime.ticksPerMonth);
      expect(state['isoDate'], '2026-02-01T00:00');
      expect(state['running'], isFalse);
      expect(
        bridge.simulation!.save(),
        orderedEquals(reference.simulation!.save()),
      );
    },
  );

  testWidgets(
    'one tap shows turn progress and repeat taps cannot queue a second turn',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await loadArabicFont();
      final _PendingTurnBridge bridge = _PendingTurnBridge(map);
      final GameController controller = GameController(bridge)
        ..startCampaign('EGY');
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
      await tester.tap(find.text('شهر'));
      await tester.pump();
      final Finder pending = find.text('جاري حساب الشهر…');
      expect(pending, findsOneWidget);
      await expectLater(
        find.byType(MapScreen),
        matchesGoldenFile('goldens/phone_turn_resolving_ar.png'),
      );
      await tester.tap(pending, warnIfMissed: false);
      await controller.nextMonth();
      expect(bridge.requests, 1);
      expect(controller.state!['tick'], 0);
      final Json reply = bridge.stateResponse();
      (reply['state'] as Json)['tick'] = GameTime.ticksPerMonth;
      bridge.result.complete(reply);
      await tester.pump();
      await tester.pump();
      expect(pending, findsNothing);
      expect(controller.state!['tick'], GameTime.ticksPerMonth);
    },
  );
}
