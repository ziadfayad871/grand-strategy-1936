import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/bridge/game_bridge.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/politics/province_orders.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';

void main() {
  late GameBridge bridge;
  setUp(() {
    bridge = GameBridge(File('assets/maps/world-2026.gsmap').readAsBytesSync())
      ..newGame('EGY', false, 1);
  });

  test('a core is a province the nation claims or holds unclaimed', () {
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    final int cores = ProvinceOrders.coresOf(sim.world, player.id);
    expect(cores, greaterThan(0));
    final province = sim.world.provinces.firstWhere(
      (p) => p.controller == player.id,
    );
    expect(ProvinceOrders.isCore(province, player.id), isTrue);
  });

  test('festival costs money and brings unrest down', () {
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    final province = sim.world.provinces.firstWhere(
      (p) => p.controller == player.id,
    );
    province.unrest = 50;
    player.treasury = 100000;
    final int before = player.treasury;
    final result = bridge.command(CommandType.festival, provinceId: province.id);
    expect(result['accepted'], isTrue);
    expect(player.treasury, lessThan(before));
    expect(province.unrest, 50 - ProvinceOrders.festivalUnrest);
  });

  test('assimilate makes the province a core and raises unrest a little', () {
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    final province = sim.world.provinces.firstWhere(
      (p) => p.controller == player.id && p.claimedBy != player.id,
    );
    player.treasury = 100000;
    final int unrest = province.unrest;
    final result = bridge.command(CommandType.assimilate, provinceId: province.id);
    expect(result['accepted'], isTrue);
    expect(province.claimedBy, player.id);
    expect(ProvinceOrders.isCore(province, player.id), isTrue);
    expect(province.unrest, unrest + ProvinceOrders.assimilateUnrest);
  });

  test('plunder only works on ground you occupy, and it pays', () {
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    final ProvinceState own = sim.world.provinces.firstWhere(
      (p) => p.controller == player.id,
    );
    expect(
      bridge.command(CommandType.plunder, provinceId: own.id)['accepted'],
      isFalse,
    );
    final ProvinceState foreign = sim.world.provinces.firstWhere(
      (p) => p.owner != player.id,
    );
    foreign.controller = player.id;
    foreign.wealth = 300;
    final int before = player.treasury;
    final result = bridge.command(CommandType.plunder, provinceId: foreign.id);
    expect(result['accepted'], isTrue);
    expect(foreign.wealth, 200);
    expect(player.treasury, before + 100);
  });

  test('a recruit order trains over four months and then stands up', () {
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    final province = sim.world.provinces.firstWhere(
      (p) => p.controller == player.id,
    );
    player.treasury = 500000;
    player.manpower = 500000;
    final int armiesBefore = sim.world.armies.length;
    final result = bridge.command(CommandType.recruitQueue,
        provinceId: province.id, amount: 100);
    expect(result['accepted'], isTrue);
    final order = ProvinceOrders.orderAt(sim.world, province.id, player.id)!;
    expect(order.target, 100);
    expect(order.ready, 0);
    expect(order.turnsLeft, ProvinceOrders.recruitTurns);
    expect(sim.world.armies.length, armiesBefore);

    for (int month = 0; month < ProvinceOrders.recruitTurns; month++) {
      ProvinceOrders.monthly(sim);
    }
    expect(ProvinceOrders.orderAt(sim.world, province.id, player.id), isNull);
    expect(sim.world.armies.length, armiesBefore + 1);
    expect(sim.world.armies.last.strength, 100);
    expect(sim.world.armies.last.provinceId, province.id);
  });

  test('cancelling a recruit order gives half the money back', () {
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    final province = sim.world.provinces.firstWhere(
      (p) => p.controller == player.id,
    );
    player.treasury = 500000;
    player.manpower = 500000;
    expect(
      bridge.command(CommandType.recruitQueue,
          provinceId: province.id, amount: 100)['accepted'],
      isTrue,
    );
    final int afterOrder = player.treasury;
    final int cost = ProvinceOrders.recruitCost(sim, 100);
    expect(
      bridge.command(CommandType.cancelRecruit, provinceId: province.id)['accepted'],
      isTrue,
    );
    expect(ProvinceOrders.orderAt(sim.world, province.id, player.id), isNull);
    expect(player.treasury, afterOrder + cost ~/ 2);
  });

  test('the province panel carries the decrees, the core flag and the order', () {
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    final province = sim.world.provinces.firstWhere(
      (p) => p.controller == player.id,
    );
    player.treasury = 500000;
    player.manpower = 500000;
    bridge.command(CommandType.recruitQueue, provinceId: province.id, amount: 100);
    final panel = bridge.provincePanel(province.id);
    expect(panel['isCore'], isTrue);
    expect(panel['ownerCores'], greaterThan(0));
    final order = panel['recruitOrder'] as Map<String, dynamic>;
    expect(order['target'], 100);
    expect(order['turnsLeft'], greaterThan(0));
    final decrees = (panel['decrees'] as List<dynamic>).cast<Map<String, dynamic>>();
    final ids = decrees.map((d) => d['id']).toList();
    expect(ids, containsAll(<String>[
      'festival',
      'assimilate',
      'investEconomy',
      'investInfrastructure',
      'plunder',
      'genocide',
      'abandon',
    ]));
    final festival = decrees.firstWhere((d) => d['id'] == 'festival');
    expect(festival['cost'], greaterThan(0));
    expect(festival['enabled'], isTrue);
    final plunder = decrees.firstWhere((d) => d['id'] == 'plunder');
    expect(plunder['enabled'], isFalse, reason: 'it is our own province');
  });

  test('recruit orders survive a save and a load', () {
    final sim = bridge.simulation!;
    final player = sim.world.nation(sim.world.playerNation)!;
    final province = sim.world.provinces.firstWhere(
      (p) => p.controller == player.id,
    );
    player.treasury = 500000;
    player.manpower = 500000;
    bridge.command(CommandType.recruitQueue, provinceId: province.id, amount: 80);
    final bytes = sim.save();
    final reloaded = Simulation.load(
        bytes, sim.map, sim.config);
    final order = ProvinceOrders.orderAt(
        reloaded.world, province.id, player.id);
    expect(order, isNotNull);
    expect(order!.target, 80);
    expect(order.perTurn, greaterThan(0));
  });
}
