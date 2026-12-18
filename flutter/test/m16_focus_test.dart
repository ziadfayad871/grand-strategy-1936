// M16 from the C# suite (M16_FocusTests.cs): a national focus is a promise paid
// for in months - one at a time, a path walked in order, and the country gets
// what the focus said when it lands. Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/politics/focus_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/focus_tree.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  Simulation start() {
    final Simulation simulation =
        Simulation.createNew(map, 2026, SimulationConfig(), map.findNationByTag('EGY'));
    simulation.world.paused = false;
    return simulation;
  }

  test('AFocusPaysWhenItLandsAndOnlyOneRunsAtATime', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final NationState player = world.nation(world.playerNation)!;
    final int before = player.treasury;

    final CommandResult started =
        simulation.apply(SimCommand(CommandType.startFocus, player.id, world.tick, textId: 1));
    expect(started.accepted, isTrue);
    expect(player.focusId, 1);

    // a second focus is refused while the first is running
    final CommandResult second =
        simulation.apply(SimCommand(CommandType.startFocus, player.id, world.tick, textId: 4));
    expect(second.accepted, isFalse);

    final Focus focus = FocusTree.byId(1)!;
    for (int month = 0; month < focus.months; month++) {
      FocusSystem.monthly(simulation);
    }

    expect(FocusSystem.isDone(player, 1), isTrue);
    expect(player.focusId, 0);
    expect(player.treasury, before + focus.treasury);
  });

  test('APathIsWalkedInOrder', () {
    final Simulation simulation = start();
    final NationState player = simulation.world.nation(simulation.world.playerNation)!;
    // the second industrial focus needs the first one finished
    final CommandResult early =
        simulation.apply(SimCommand(CommandType.startFocus, player.id, simulation.world.tick, textId: 2));
    expect(early.accepted, isFalse);

    simulation.apply(SimCommand(CommandType.startFocus, player.id, simulation.world.tick, textId: 1));
    for (int month = 0; month < 3; month++) {
      FocusSystem.monthly(simulation);
    }
    final CommandResult after =
        simulation.apply(SimCommand(CommandType.startFocus, player.id, simulation.world.tick, textId: 2));
    expect(after.accepted, isTrue);
  });

  test('AMilitaryFocusTouchesTheArmiesOnTheMap', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final NationState player = world.nation(world.playerNation)!;
    final int before = player.manpower;
    simulation.apply(SimCommand(CommandType.startFocus, player.id, world.tick, textId: 4));
    for (int month = 0; month < 3; month++) {
      FocusSystem.monthly(simulation);
    }
    expect(player.manpower, before + FocusTree.byId(4)!.manpower);
  });

  test('AFocusSurvivesASaveAndLoad', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final NationState player = world.nation(world.playerNation)!;
    simulation.apply(SimCommand(CommandType.startFocus, player.id, world.tick, textId: 7));
    FocusSystem.monthly(simulation);

    final WorldState loaded = SaveCodec.readWorld(SaveCodec.write(world), map);
    final NationState reloaded = loaded.nation(world.playerNation)!;
    expect(reloaded.focusId, 7);
    expect(reloaded.focusProgress, player.focusProgress);
    expect(reloaded.focusesDone, player.focusesDone);
  });
}
