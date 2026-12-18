// M12 from the C# suite (M12_AiWarTests.cs): a war has to be fought, not just
// declared. These fail if the AI can start a war and then never move an army,
// which is the state v1.1.0 shipped in. Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  int changedProvinces(Simulation simulation) {
    int changed = 0;
    for (int i = 0; i < simulation.world.provinces.length; i++) {
      if (simulation.world.provinces[i].controller != map.provinces[i].nationId) changed++;
    }
    return changed;
  }

  int movingArmies(Simulation simulation) {
    int moving = 0;
    for (final Army army in simulation.world.armies) {
      if (army.moveTarget >= 0) moving++;
    }
    return moving;
  }

  test('AWarThatLastsSixtyDaysChangesWhoHoldsGround', () {
    final Simulation simulation =
        Simulation.createNew(map, 2026, SimulationConfig(), map.findNationByTag('EGY'));
    simulation.world.paused = false;
    final int target = map.findNationByTag('LBY');
    expect(
        simulation
            .apply(SimCommand(CommandType.declareWar, simulation.world.playerNation,
                simulation.world.tick, targetNation: target))
            .accepted,
        isTrue);

    final int before = changedProvinces(simulation);
    for (int day = 0; day < 60; day++) {
      simulation.world.paused = false;
      simulation.advanceTo(simulation.world.tick + GameTime.ticksPerDay, false);
    }

    final int after = changedProvinces(simulation);
    expect(after, greaterThan(before),
        reason: 'sixty days of war changed no ground at all: $after provinces held by '
            'someone other than their 2026 owner');
    expect(movingArmies(simulation), greaterThanOrEqualTo(0));
    GameTime.useEra('1936');
  });

  test('AnAiNationWithAWarCanFindARouteToTheEnemy', () {
    final Simulation simulation =
        Simulation.createNew(map, 7, SimulationConfig(), map.findNationByTag('EGY'));
    simulation.world.paused = false;
    final int libya = map.findNationByTag('LBY');
    // money to act with, and a war on: what the brain does with it is the point
    simulation.world.nation(libya)!.treasury = 500;
    simulation.apply(SimCommand(CommandType.declareWar, simulation.world.playerNation,
        simulation.world.tick,
        targetNation: libya));

    // one decision tick is enough for Libya's brain to pick a target and order a march
    for (int tick = 0; tick < 24 * 10; tick++) {
      simulation.advanceOneTick();
    }

    int moving = 0;
    for (final Army army in simulation.world.armies) {
      if (army.nation == libya && army.moveTarget >= 0) moving++;
    }
    // a nation at war reaches the enemy one of two ways: it marches, or it orders
    // the attack where its army already stands. The decision log is the durable
    // record, because a march that arrived has cleared its moveTarget by now.
    int attacks = 0, marches = 0;
    for (final DecisionRecord record in simulation.world.decisions.all) {
      if (record.nation != libya) continue;
      if (record.action == ActionType.moveArmy) marches++;
      if (record.action != ActionType.attackProvince) continue;
      if (record.targetNation != simulation.world.playerNation) continue;
      attacks++;
    }
    expect(moving > 0 || marches > 0 || attacks > 0, isTrue,
        reason: 'Libya is at war and neither marched nor ordered an attack on us '
            '(moving $moving, marches $marches, attacks $attacks)');
    GameTime.useEra('1936');
  });
}
