import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/sim/narrative/event_prose.dart';

/// The month report is the one piece of prose the player reads every turn, so
/// it is checked against the engine that writes it, and checked for reading as
/// sentences rather than merely for existing.
void main() {
  test('a round count is said the way Arabic counts it', () {
    expect(EventProse.rounds(1), 'جولة واحدة');
    expect(EventProse.rounds(2), 'جولتين');
    expect(EventProse.rounds(7), '7 جولات');
    expect(EventProse.rounds(12), '12 جولة');
  });

  // Every kind of line the report can write carries one of these; a line with
  // none of them is a fragment, not a sentence.
  const List<String> verbs = <String>[
    'أعلنت', 'سلام', 'حلف', 'نقضت', 'احتلت', 'طالبت', 'وقف إطلاق', 'خلص',
    'خرجت', 'قامت', 'بتهجم', 'وقعت', 'تحالف', 'انقلاب', 'إضرابات', 'اتكشف',
    'صمدت',
  ];

  test('every line a month writes reads as a sentence', () async {
    final GameBridge bridge =
        GameBridge(File('assets/maps/world-2026.gsmap').readAsBytesSync());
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
      expect(line.trim(), isNotEmpty, reason: 'an empty line');
      expect(line.contains('  '), isFalse, reason: 'a gap in: $line');
      expect(line.startsWith(' '), isFalse, reason: 'a leading space in: $line');
      expect(line.endsWith(' '), isFalse, reason: 'a trailing space in: $line');
      final List<String> words = line.split(' ');
      for (int i = 1; i < words.length; i++) {
        expect(words[i], isNot(words[i - 1]), reason: 'a word twice: $line');
      }
      if (line.startsWith('معركة')) {
        expect(line.startsWith('معركة في '), isTrue, reason: line);
        expect(line.contains(': '), isTrue, reason: line);
      }
      expect(verbs.any(line.contains), isTrue, reason: 'no verb in: $line');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
