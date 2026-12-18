// M30 from the C# suite: the console exists only in a world started with it, and
// each cheat does exactly one thing. Ported case for case from M30_CheatTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/cheats.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation world(int seed, bool cheats) {
    final Simulation simulation = Simulation.createNew(map, seed, SimulationConfig(), 1);
    simulation.world.cheatsEnabled = cheats;
    return simulation;
  }

  CommandResult cheat(Simulation simulation, int kind, int amount) => simulation.apply(
      SimCommand(CommandType.applyCheat, simulation.world.playerNation, simulation.world.tick,
          amount: kind, textId: amount));

  test('AWorldStartedWithoutCheatsRefusesEveryCheat', () {
    final Simulation simulation = world(151, false);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final int before = player.treasury;

    final CommandResult result = cheat(simulation, Cheats.money, 500);

    expect(result.outcome, CommandOutcome.rejectedNotAllowed);
    expect(player.treasury, before);
  });

  test('TheAmountHeTypesIsTheAmountThatLands', () {
    final Simulation simulation = world(152, true);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.treasury = 10;

    expect(cheat(simulation, Cheats.money, 3750).outcome, CommandOutcome.accepted);

    expect(player.treasury, 3760);
  });

  test('AnAmountThatWouldDoNothingOrOverflowIsRefused', () {
    final Simulation simulation = world(158, true);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.treasury = 10;
    player.manpower = 10;

    expect(cheat(simulation, Cheats.money, 0).outcome, CommandOutcome.rejectedInvalidTarget);
    expect(cheat(simulation, Cheats.money, Cheats.maxMoney + 1).outcome, CommandOutcome.rejectedInvalidTarget);
    expect(cheat(simulation, Cheats.manpower, -5).outcome, CommandOutcome.rejectedInvalidTarget);
    expect(player.treasury, 10);
    expect(player.manpower, 10);
  });

  test('ManpowerAndStabilityFollowTheSameRule', () {
    final Simulation simulation = world(153, true);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.manpower = 5;
    player.stability = 20;

    // the console takes men now: 250000 men is 250 in the thousands manpower is kept in
    cheat(simulation, Cheats.manpower, 250000);
    cheat(simulation, Cheats.stability, 55);

    expect(player.manpower, 255);
    expect(player.stability, 55);
  });

  test('FinishingBuildsTouchesOnlyYourOwnProvinces', () {
    final Simulation simulation = world(154, true);
    final WorldState worldState = simulation.world;
    final NationState player = worldState.nations[worldState.playerNation];
    int mine = -1, theirs = -1;
    for (int i = 0; i < worldState.provinces.length && (mine < 0 || theirs < 0); i++) {
      final ProvinceState province = worldState.provinces[i];
      if (province.controller == player.id && mine < 0) {
        province.building = BuildingKind.farm;
        province.buildProgress = 10;
        mine = i;
      } else if (province.controller != player.id && theirs < 0) {
        province.building = BuildingKind.farm;
        province.buildProgress = 10;
        theirs = i;
      }
    }
    expect(mine >= 0 && theirs >= 0, isTrue);

    cheat(simulation, Cheats.finishBuilds, 1);

    expect(worldState.provinces[mine].buildProgress, 100);
    expect(worldState.provinces[theirs].buildProgress, 10);
  });

  test('AnUnknownCheatIsRefused', () {
    final Simulation simulation = world(155, true);
    expect(cheat(simulation, 99, 5).outcome, CommandOutcome.rejectedInvalidTarget);
  });

  test('TheCheatFlagSurvivesASave', () {
    final Simulation simulation = world(156, true);
    expect(SaveCodec.readWorld(simulation.save(), map).cheatsEnabled, isTrue);

    final Simulation straight = world(157, false);
    expect(SaveCodec.readWorld(straight.save(), straight.map).cheatsEnabled, isFalse);
  });
}
