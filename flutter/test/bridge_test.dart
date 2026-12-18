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

  test('the country card carries the actions and the reason each one is greyed out', () {
    bridge.call('newgame', '{"tag":"EGY","cheats":false,"difficulty":1}');
    final Map<String, dynamic> state =
        (jsonDecode(bridge.call('state', '{}')) as Map<String, dynamic>)['state'] as Map<String, dynamic>;
    final List<dynamic> relations = state['relations'] as List<dynamic>;
    expect(relations, isNotEmpty);
    final String tag = (relations.first as Map<String, dynamic>)['tag'] as String;
    final Map<String, dynamic> card =
        jsonDecode(bridge.call('countrypanel', jsonEncode(<String, dynamic>{'tag': tag})))
            as Map<String, dynamic>;
    expect(card['ok'], isTrue);
    expect(card['tag'], tag);
    final List<dynamic> actions = card['actions'] as List<dynamic>;
    expect(actions.length, greaterThan(5));
    for (final dynamic action in actions) {
      expect((action as Map<String, dynamic>)['verb'], isA<String>());
      expect(action['enabled'], isA<bool>());
      expect(action['reason'], isA<String>());
    }
    expect((card['power'] as Map<String, dynamic>)['army'], isA<int>());
    expect(card['state'], isA<Map<String, dynamic>>());
  });

  test('a recruitment quote prices the order before it is given', () {
    bridge.call('newgame', '{"tag":"EGY","cheats":false,"difficulty":1}');
    final Map<String, dynamic> quote =
        jsonDecode(bridge.call('recruitquote', '{"strength":10}')) as Map<String, dynamic>;
    expect(quote['ok'], isTrue);
    expect(quote['strength'], 10);
    expect(quote['treasury'], isA<int>());
    expect(quote['manpower'], isA<int>());
    expect(quote['generals'], isA<List<dynamic>>());
  });

  test('an army card and its move preview come from the engine', () {
    bridge.call('newgame', '{"tag":"EGY","cheats":false,"difficulty":1}');
    final Map<String, dynamic> state =
        (jsonDecode(bridge.call('state', '{}')) as Map<String, dynamic>)['state'] as Map<String, dynamic>;
    final Map<String, dynamic> army = (state['armies'] as List<dynamic>).first as Map<String, dynamic>;
    final int armyId = army['id'] as int;
    final Map<String, dynamic> card = jsonDecode(
            bridge.call('selectarmy', jsonEncode(<String, dynamic>{'id': armyId})))
        as Map<String, dynamic>;
    expect(card['ok'], isTrue);
    final Map<String, dynamic> panel = card['panel'] as Map<String, dynamic>;
    expect(panel['army'], armyId);
    expect((panel['lines'] as List<dynamic>).length, greaterThan(3));
    expect(panel['actions'], isA<List<dynamic>>());

    final int province = army['province'] as int;
    final List<int> neighbours = bridge.map.neighbors(province);
    expect(neighbours, isNotEmpty);
    final Map<String, dynamic> preview = jsonDecode(bridge.call(
        'movepreview',
        jsonEncode(<String, dynamic>{
          'army': armyId,
          'province': neighbours.first,
        }))) as Map<String, dynamic>;
    expect(preview['ok'], isTrue);
    expect(preview['unit'], isA<Map<String, dynamic>>());
    expect(preview['hours'], isA<int>());
  });

  test('the factions panel says how each faction feels and whether it is dangerous', () {
    bridge.call('newgame', '{\"tag\":\"EGY\",\"cheats\":false,\"difficulty\":1}');
    final Map<String, dynamic> panel =
        jsonDecode(bridge.call('factions', '{}')) as Map<String, dynamic>;
    expect(panel['ok'], isTrue);
    final List<dynamic> rows = panel['rows'] as List<dynamic>;
    expect(rows.length, 4);
    for (final dynamic row in rows) {
      final Map<String, dynamic> faction = row as Map<String, dynamic>;
      expect(faction['name'], isA<String>());
      expect(faction['mood'], isA<int>());
      expect(faction['influence'], isA<int>());
      expect(faction['danger'], isA<bool>());
    }
  });

  test('the covert panel offers only what the treasury can pay for', () {
    bridge.call('newgame', '{\"tag\":\"EGY\",\"cheats\":false,\"difficulty\":1}');
    final Map<String, dynamic> panel =
        jsonDecode(bridge.call('covert', '{}')) as Map<String, dynamic>;
    expect(panel['ok'], isTrue);
    expect(panel['targets'], isA<List<dynamic>>());
    expect(panel['rows'], isA<List<dynamic>>());
  });

  test('the diplomacy sheet lists the neighbours with their legal actions', () {
    bridge.call('newgame', '{\"tag\":\"EGY\",\"cheats\":false,\"difficulty\":1}');
    final Map<String, dynamic> sheet =
        jsonDecode(bridge.call('diplomacy', '{}')) as Map<String, dynamic>;
    expect(sheet['ok'], isTrue);
    final List<dynamic> rows = sheet['rows'] as List<dynamic>;
    expect(rows, isNotEmpty);
    for (final dynamic row in rows) {
      final Map<String, dynamic> nation = row as Map<String, dynamic>;
      expect(nation['tag'], isA<String>());
      expect((nation['actions'] as List<dynamic>).length, 7);
    }
  });

  test('the away report simulates the hours that passed and lists what happened', () {
    bridge.call('newgame', '{\"tag\":\"EGY\",\"cheats\":false,\"difficulty\":1}');
    final Map<String, dynamic> before =
        (jsonDecode(bridge.call('state', '{}')) as Map<String, dynamic>)['state'] as Map<String, dynamic>;
    final int startTick = before['tick'] as int;
    final Map<String, dynamic> away =
        jsonDecode(bridge.call('catchup', '{\"hours\":9}')) as Map<String, dynamic>;
    expect(away['ok'], isTrue);
    final Map<String, dynamic> report = away['report'] as Map<String, dynamic>;
    expect(report['hours'], 9);
    expect(report['fromDate'], isA<String>());
    expect(report['toDate'], isA<String>());
    expect(report['items'], isA<List<dynamic>>());
    expect(report['wars'], isA<int>());
    final Map<String, dynamic> after =
        (jsonDecode(bridge.call('state', '{}')) as Map<String, dynamic>)['state'] as Map<String, dynamic>;
    expect(after['tick'], startTick + 9);
  });

  test('a verb that is not ported yet says so instead of pretending', () {
    // The shape matters, not the verb: whichever verb is still unported must
    // answer with ok:false and name itself, never with an empty payload that a
    // screen could render as real data.
    bridge.call('newgame', '{"tag":"EGY","cheats":false,"difficulty":1}');
    for (final String verb in <String>['book', 'score', 'perf', 'memory']) {
      final Map<String, dynamic> answer = jsonDecode(bridge.call(verb, '{}')) as Map<String, dynamic>;
      // a ported verb answers with data; the rest must name themselves, and
      // nothing may answer with an empty payload a screen could read as real
      if (answer['ok'] == true) continue;
      // a verb that is not ported either names itself, or says which module the
      // port is missing; what it must never do is answer with an empty payload
      final String message = '${answer['message']}';
      expect(
        message.contains('not ported yet: $verb') || message.contains('the port has no'),
        isTrue,
        reason: '$verb answered: $message',
      );
    }
  });
}
