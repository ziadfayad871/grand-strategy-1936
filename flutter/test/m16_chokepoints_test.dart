// M16 from the C# suite: a waterway is leverage, not decoration. The nation holding
// the province that commands it is paid, a war or an occupation closes it, and a
// closed waterway earns nobody anything while costing every trader something.
// Ported case for case from M16_ChokepointsTests.cs, on the 2026 map.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/economy/chokepoints.dart';
import 'package:imperium/src/sim/military/occupation_resistance.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  Simulation newGame() {
    final SimulationConfig config = SimulationConfig()..aiDecisionTicks = 1000000;
    final Simulation simulation =
        Simulation.createNew(map, 2026, config, map.findNationByTag('EGY'));
    simulation.world.paused = false;
    return simulation;
  }

  void months(Simulation simulation, int count) {
    for (int i = 0; i < count; i++) {
      simulation.world.paused = false;
      simulation.advanceTo(simulation.world.tick + GameTime.ticksPerMonth, false);
    }
  }

  test('TheSuezCanalIsResolvedToEgyptsOwnProvince', () {
    final List<int> ids = Chokepoints.resolve(map);
    expect(ids.length, Chokepoints.all.length);
    final int suez = ids[0];
    expect(suez >= 0, isTrue, reason: 'Suez did not resolve to a province');
    final Simulation simulation = newGame();
    expect(simulation.world.provinces[suez].owner, map.findNationByTag('EGY'));
  });

  test('TheHolderIsPaidWhileTheWaterwayIsOpenAndWarStopsIt', () {
    final Simulation simulation = newGame();
    final int egypt = map.findNationByTag('EGY');
    final List<int> ids = Chokepoints.resolve(map);

    months(simulation, 1);
    final NationState player = simulation.world.nations[egypt];
    final int paid = player.tradeIncome;
    expect(paid, greaterThan(0), reason: 'the holder of an open Suez was paid nothing');

    final ChokepointStatus open = Chokepoints.snapshot(simulation, ids)[0];
    expect(open.open, isTrue);
    expect(open.income, paid);

    // a war closes it: nobody gets through, including the holder
    player.atWarWith.add(map.findNationByTag('LBY'));
    months(simulation, 1);
    final ChokepointStatus closed = Chokepoints.snapshot(simulation, ids)[0];
    expect(closed.open, isFalse);
    expect(closed.income, 0);
    expect(player.tradeIncome, lessThanOrEqualTo(0),
        reason: 'war still paid the holder for the canal');
  });

  test('AClosedWaterwayCostsTheTradersSomething', () {
    final Simulation simulation = newGame();
    final List<int> ids = Chokepoints.resolve(map);
    final int suez = ids[0];

    // one month of production first, so there is trade to hurt
    months(simulation, 1);

    // occupy the canal: the sovereign no longer stands on its own ground, so
    // nothing passes
    final ProvinceState province = simulation.world.provinces[suez];
    final int occupier = map.findNationByTag('LBY');
    province.controller = occupier;

    NationState? trader;
    for (int i = 1; i < simulation.world.nations.length; i++) {
      final NationState candidate = simulation.world.nations[i];
      if (candidate.id == map.findNationByTag('EGY') || candidate.id == occupier) continue;
      if (candidate.goods > 0) {
        trader = candidate;
        break;
      }
    }
    expect(trader, isNotNull);

    months(simulation, 1);

    final ChokepointStatus status = Chokepoints.snapshot(simulation, ids)[0];
    expect(status.open, isFalse);
    expect(status.income, 0);
    expect(trader!.tradeIncome, lessThan(0), reason: 'a closed canal cost the traders nothing');
    expect(province.controller, occupier);
    expect(province.resistance, GameTime.daysPerMonth * OccupationResistance.dailyRise);
    // monthly tax or other income can still raise the total treasury
    expect(trader.tradeIncome, -1);
  });
}
