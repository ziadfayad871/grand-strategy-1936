// M32 from the C# suite: the court only hears a breach, and the fine is a tenth of
// the breaker's treasury. Ported case for case from M32_CourtTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/international_court.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation([int seed = 320]) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  int other(WorldState world, int player) {
    for (int i = 1; i < world.nations.length; i++) {
      if (i != player) return i;
    }
    return 0;
  }

  test('ACaseNeedsABreach', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int foe = other(world, player);
    world.nations[player].treasury = 500;

    expect(
        simulation
            .apply(SimCommand(CommandType.fileCourtCase, player, world.tick, targetNation: foe))
            .outcome,
        isNot(CommandOutcome.accepted));
  });

  test('ABreachOpensACaseAndTheFineMoves', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int foe = other(world, player);
    final NationState defendant = world.nations[foe];
    defendant.treasury = 400;
    world.nations[player].treasury = 500;
    // the defendant broke a treaty against the player one day ago
    world.events.append(SimEvent(world.tick - 24, EventType.treatyBroken, foe, player, -1, -1, 0, -1,
        Visibility.publicAll));

    expect(InternationalCourt.hasOpenCase(world, player, foe), greaterThanOrEqualTo(0));
    final int before = world.nations[player].treasury;
    expect(
        simulation
            .apply(SimCommand(CommandType.fileCourtCase, player, world.tick, targetNation: foe))
            .outcome,
        CommandOutcome.accepted);

    // a tenth of 400, but the minimum is 50
    expect(defendant.treasury, 400 - 50);
    expect(world.nations[player].treasury, before - InternationalCourt.filingCost + 50);
    bool ruled = false;
    for (int i = 0; i < world.events.count; i++) {
      final SimEvent e = world.events[i];
      if (e.type == EventType.courtRuling && e.actor == player && e.target == foe) ruled = true;
    }
    expect(ruled, isTrue);
  });

  test('AnOldBreachFallsOutsideTheWindow', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int foe = other(world, player);
    world.events.append(SimEvent(world.tick - InternationalCourt.caseWindowTicks - 48,
        EventType.treatyBroken, foe, player, -1, -1, 0, -1, Visibility.publicAll));

    expect(InternationalCourt.hasOpenCase(world, player, foe), lessThan(0));
  });
}
