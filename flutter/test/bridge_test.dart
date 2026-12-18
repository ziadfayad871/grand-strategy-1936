// The bridge is the contract the screens read. These tests walk the same path a
// screen does: boot, start a campaign, read the state, tap a province, save, load.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';

Uint8List _mapBytes([String era = '2026']) =>
    File('assets/maps/world-$era.gsmap').readAsBytesSync();

void main() {
  late GameBridge bridge;

  setUp(() {
    bridge = GameBridge(_mapBytes());
  });

  test('boot lists the nations that hold ground, heaviest first', () {
    final Map<String, dynamic> boot = jsonDecode(bridge.call('boot', '{}')) as Map<String, dynamic>;
    expect(boot['ok'], isTrue);
    expect(boot['kind'], 'boot');
    expect(boot['era'], '2026');
    final List<dynamic> nations = boot['nations'] as List<dynamic>;
    expect(nations.length, greaterThan(100));
    final int first = (nations.first as Map<String, dynamic>)['provinces'] as int;
    final int last = (nations.last as Map<String, dynamic>)['provinces'] as int;
    expect(first, greaterThanOrEqualTo(last));
  });

  test('a new campaign answers with the state a screen renders', () {
    final Map<String, dynamic> started =
        jsonDecode(bridge.call('newgame', '{"tag":"EGY","cheats":false,"difficulty":1}')) as Map<String, dynamic>;
    expect(started['ok'], isTrue);
    final Map<String, dynamic> state = started['state'] as Map<String, dynamic>;
    final Map<String, dynamic> player = state['player'] as Map<String, dynamic>;
    expect(player['tag'], 'EGY');
    expect(state['paused'], isTrue);
    expect(state['owners'], isA<String>());
    expect(state['armies'], isA<List<dynamic>>());
    expect((state['armies'] as List<dynamic>), isNotEmpty);
    expect(state['date'], isA<String>());
  });

  test('a province card carries the engine numbers for that province', () {
    bridge.call('newgame', '{"tag":"EGY","cheats":false,"difficulty":1}');
    final Map<String, dynamic> state =
        (jsonDecode(bridge.call('state', '{}')) as Map<String, dynamic>)['state'] as Map<String, dynamic>;
    final Map<String, dynamic> player = state['player'] as Map<String, dynamic>;
    expect(player['provinces'], greaterThan(0));

    final Map<String, dynamic> boot = jsonDecode(bridge.call('boot', '{}')) as Map<String, dynamic>;
    expect((boot['nations'] as List<dynamic>), isNotEmpty);

    final Map<String, dynamic> card =
        jsonDecode(bridge.call('selectprovince', '{"id":0}')) as Map<String, dynamic>;
    expect(card['ok'], isTrue);
    expect(card['title'], isA<String>());
    expect(card['population'], isA<int>());
    expect(card['religionLine'], isA<String>());
  });

  test('the clock advances and the state follows it', () {
    bridge.call('newgame', '{"tag":"EGY","cheats":false,"difficulty":1}');
    final Map<String, dynamic> ticked =
        jsonDecode(bridge.call('tick', '{"ticks":24}')) as Map<String, dynamic>;
    expect(ticked['ok'], isTrue);
    final Map<String, dynamic> state = ticked['state'] as Map<String, dynamic>;
    expect(state['tick'], greaterThanOrEqualTo(24));
    expect(state['simulated'], 24);
  });

  test('a save loads back at the same tick with the same player', () {
    bridge.call('newgame', '{"tag":"EGY","cheats":false,"difficulty":1}');
    bridge.call('tick', '{"ticks":12}');
    final Map<String, dynamic> saved = jsonDecode(bridge.call('save', '{}')) as Map<String, dynamic>;
    expect(saved['ok'], isTrue);
    final String data = saved['base64'] as String;
    expect(data, isNotEmpty);

    final Map<String, dynamic> loaded =
        jsonDecode(bridge.call('load', jsonEncode(<String, dynamic>{'data': data}))) as Map<String, dynamic>;
    expect(loaded['ok'], isTrue);
    final Map<String, dynamic> state = loaded['state'] as Map<String, dynamic>;
    expect(state['tick'], greaterThanOrEqualTo(12));
    expect((state['player'] as Map<String, dynamic>)['tag'], 'EGY');
  });

  test('a verb that is not ported yet says so instead of pretending', () {
    final Map<String, dynamic> answer =
        jsonDecode(bridge.call('countrypanel', '{"tag":"EGY"}')) as Map<String, dynamic>;
    expect(answer['ok'], isFalse);
    expect(answer['message'], contains('not ported yet'));
  });
}
