import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/economy/production_system.dart';

void main() {
  test(
    'the factory line quotes the real charge and the real monthly goods gain',
    () {
      final bytes = File('assets/maps/world-2026.gsmap').readAsBytesSync();
      final unbuilt = GameBridge(bytes)..newGame('EGY', false, 1);
      final built = GameBridge(bytes)..newGame('EGY', false, 1);
      final sim = built.simulation!;
      final nation = sim.world.nation(sim.world.playerNation)!;
      final int id = sim.world.provinces
          .firstWhere(
            (p) => p.controller == nation.id && p.building == BuildingKind.none,
          )
          .id;
      final quote = built.provincePanel(id)['goodsForecast'] as Json;
      final int treasury = nation.treasury;
      expect(quote['factoryGoodsGain'], isPositive);
      expect(
        built.command(
          CommandType.buildBuilding,
          provinceId: id,
          amount: BuildingKind.civilianFactory,
        )['accepted'],
        isTrue,
      );
      expect(treasury - nation.treasury, quote['factoryCost']);
      ProductionSystem.monthly(unbuilt.simulation!);
      ProductionSystem.monthly(sim);
      final base = unbuilt.simulation!.world.provinces[id];
      final improved = sim.world.provinces[id];
      expect(base.goods, quote['goods']);
      expect(improved.goods - base.goods, quote['factoryGoodsGain']);
      final after = built.provincePanel(id)['goodsForecast'] as Json;
      expect(
        after['factoryCost'],
        isNull,
        reason: 'the occupied building slot is not an offer to replace it',
      );
    },
  );
}
