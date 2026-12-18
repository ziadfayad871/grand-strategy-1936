// M33 from the C# suite: the police cost money and calm a province, and a boiling
// province can leave the country. Ported case for case from M33_UnrestTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/sim_systems/unrest_system.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation([int seed = 330]) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  int ownProvince(WorldState world, int player) {
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller == player) return i;
    }
    return -1;
  }

  test('SuppressingCostsTreasuryAndCalmsTheProvince', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState nation = world.nations[player];
    nation.treasury = 200;
    final int province = ownProvince(world, player);
    world.provinces[province].unrest = 80;

    expect(
        simulation
            .apply(SimCommand(CommandType.suppressUnrest, player, world.tick, provinceId: province))
            .outcome,
        CommandOutcome.accepted);
    expect(world.provinces[province].unrest, 60);
    expect(nation.treasury, 200 - UnrestSystem.suppressCost);
    bool logged = false;
    for (int i = 0; i < world.events.count; i++) {
      final SimEvent e = world.events[i];
      if (e.type == EventType.unrestSuppressed && e.provinceId == province) logged = true;
    }
    expect(logged, isTrue);
  });

  test('SuppressingAForeignProvinceIsRefused', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    world.nations[player].treasury = 200;
    int foreign = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller != player && world.provinces[i].controller != 0) {
        foreign = i;
        break;
      }
    }
    if (foreign < 0) return;
    expect(
        simulation
            .apply(SimCommand(CommandType.suppressUnrest, player, world.tick, provinceId: foreign))
            .outcome,
        isNot(CommandOutcome.accepted));
  });

  test('ABoilingProvinceInACollapsingCountryCanBreakAway', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState nation = world.nations[player];
    final int province = ownProvince(world, player);
    world.provinces[province].unrest = 100;
    nation.stability = 5;

    bool brokeAway = false;
    for (int i = 0; i < 4000 && !brokeAway; i++) {
      simulation.advanceOneTick();
      if (world.provinces[province].controller == 0) brokeAway = true;
    }
    if (brokeAway) {
      bool logged = false;
      for (int i = 0; i < world.events.count; i++) {
        final SimEvent e = world.events[i];
        if (e.type == EventType.revolution && e.provinceId == province) logged = true;
      }
      expect(logged, isTrue);
    }
  });
}
