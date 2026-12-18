import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/ui/game_controller.dart';

void main() {
  test(
    'a move taken from the country card spends and refreshes the open card',
    () {
      final GameBridge bridge = GameBridge(
        File('assets/maps/world-2026.gsmap').readAsBytesSync(),
      );
      final GameController controller = GameController(bridge)
        ..startCampaign('EGY');
      final sim = bridge.simulation!;
      final player = sim.world.nation(sim.world.playerNation)!;
      final target = sim.world.nations.firstWhere((n) => n.tag == 'LBY');
      final int relation = sim.world.relation(player.id, target.id);
      final int treasury = player.treasury;
      controller.openCountry(target.tag);
      final Json card = controller.countryCard!;
      final Json improve = (card['actions'] as List<dynamic>)
          .cast<Json>()
          .firstWhere((Json row) => row['verb'] == 'relations');
      expect(improve['enabled'], isTrue);
      controller.order('${improve['verb']}', <String, dynamic>{
        'tag': target.tag,
      });
      expect(sim.world.relation(player.id, target.id), greaterThan(relation));
      expect(player.treasury, lessThan(treasury));
      final Json after = controller.countryCard!;
      expect(
        identical(after, card),
        isFalse,
        reason: 'the open card is rebuilt from the world after the move',
      );
      expect(
        controller.message,
        isEmpty,
        reason: 'an accepted move is not an error message',
      );
    },
  );
}
