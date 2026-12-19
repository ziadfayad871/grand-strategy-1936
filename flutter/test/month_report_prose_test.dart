import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/sim/narrative/event_prose.dart';

/// The month report is the one piece of prose the player reads every turn, so
/// it is checked against the engine that writes it, not against samples.
void main() {
  test('a round count is said the way Arabic counts it', () {
    expect(EventProse.rounds(1), 'جولة واحدة');
    expect(EventProse.rounds(2), 'جولتين');
    expect(EventProse.rounds(7), '7 جولات');
    expect(EventProse.rounds(12), '12 جولة');
  });

  test('every line a month writes is whole', () async {
    final GameBridge bridge =
        GameBridge(File('assets/maps/world-aoc.gsmap').readAsBytesSync());
    bridge.newGame('EGY', false, 1);
    final List<String> lines = <String>[];
    for (int month = 0; month < 2; month++) {
      final Json answer = await bridge.advanceMonth();
      expect(answer['ok'], isTrue);
      final Json state = answer['state'] as Json? ?? <String, dynamic>{};
      for (final dynamic row in (state['monthReport'] as List<dynamic>? ?? <dynamic>[])) {
        lines.add('${(row as Json)['text']}');
      }
    }
    expect(lines, isNotEmpty);
    for (final String line in lines) {
      expect(line.trim(), isNotEmpty);
      expect(line.contains('  '), isFalse, reason: 'a gap in: $line');
      expect(line.startsWith(' '), isFalse, reason: 'a leading space in: $line');
      // a battle names the ground it was fought on, in a sentence
      if (line.startsWith('معركة')) {
        expect(line.startsWith('معركة في '), isTrue, reason: line);
        expect(line.contains(': '), isTrue, reason: line);
      }
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
