// M14 from the C# suite (M14_GroundCostsTests.cs): ground has to cost something.
// A province defends itself with local resistance, so a march into it forces a
// fight and never flips the flag for free. Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  test('SixtyDaysOfWarProduceBattlesAndNoProvinceWalksOver', () {
    final Simulation simulation =
        Simulation.createNew(map, 2026, SimulationConfig(), map.findNationByTag('EGY'));
    simulation.world.paused = false;
    simulation.apply(SimCommand(CommandType.declareWar, simulation.world.playerNation,
        simulation.world.tick,
        targetNation: map.findNationByTag('LBY')));
    for (int day = 0; day < 60; day++) {
      simulation.world.paused = false;
      simulation.advanceTo(simulation.world.tick + GameTime.ticksPerDay, false);
    }

    final List<SimEvent> events = simulation.world.events.between(0, simulation.world.tick);
    final List<SimEvent> battles =
        events.where((SimEvent e) => e.type == EventType.battleFought).toList();
    final List<SimEvent> occupations =
        events.where((SimEvent e) => e.type == EventType.provinceOccupied).toList();

    expect(battles, isNotEmpty, reason: 'sixty days of war produced no battle at all');

    // every province that changed hands was fought over first
    for (final SimEvent occupation in occupations) {
      final bool fought = battles.any((SimEvent b) =>
          b.provinceId == occupation.provinceId && b.tick <= occupation.tick);
      expect(fought, isTrue,
          reason: 'province ${occupation.provinceId} changed hands with no fight over it');
    }
  });
}
