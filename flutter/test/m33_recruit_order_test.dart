// M33 from the C# suite: a recruitment order carries its size, its bill and its
// commander. Ported case for case from M33_RecruitOrderTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation world(int seed) {
    final Simulation simulation = Simulation.createNew(map, seed, SimulationConfig(), 1);
    simulation.world.paused = false;
    return simulation;
  }

  test('TheBillRisesWithTheSizeHePicks', () {
    final Simulation simulation = world(501);
    final SimulationConfig config = simulation.config;
    final (int smallTreasury, int smallManpower) = Simulation.recruitQuote(config, 5);
    final (int bigTreasury, int bigManpower) = Simulation.recruitQuote(config, 50);

    expect(bigTreasury, greaterThan(smallTreasury),
        reason: 'fifty thousand men must cost more than five');
    expect(smallManpower, 5);
    expect(bigManpower, 50);
  });

  test('HeIsChargedTheQuotedPriceAndNoMore', () {
    final Simulation simulation = world(502);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.treasury = 5000;
    player.manpower = 500;
    final (int cost, int _) = Simulation.recruitQuote(simulation.config, 20);
    final int before = player.treasury;

    final CommandResult result = simulation.apply(SimCommand(
      CommandType.recruitArmy,
      player.id,
      simulation.world.tick,
      provinceId: player.capitalProvince,
      amount: 20,
    ));

    expect(result.outcome, CommandOutcome.accepted);
    expect(player.treasury, before - cost);
  });

  test('AnOrderTooBigForHisTreasuryIsRefused', () {
    final Simulation simulation = world(503);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.treasury = 1;
    final int armies = simulation.world.armies.length;

    final CommandResult result = simulation.apply(SimCommand(
      CommandType.recruitArmy,
      player.id,
      simulation.world.tick,
      provinceId: player.capitalProvince,
      amount: 100,
    ));

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(simulation.world.armies.length, armies);
  });

  test('TheCommanderHeNamesLeadsTheNewArmy', () {
    final Simulation simulation = world(504);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.treasury = 5000;
    player.manpower = 500;
    General? mine;
    for (final General general in simulation.world.generals) {
      if (general.nation == player.id) {
        mine = general;
        break;
      }
    }
    expect(mine, isNotNull);

    simulation.apply(SimCommand(
      CommandType.recruitArmy,
      player.id,
      simulation.world.tick,
      provinceId: player.capitalProvince,
      amount: 10,
      textId: mine!.id,
    ));

    Army? led;
    for (final Army army in simulation.world.armies) {
      if (army.generalId == mine.id) led = army;
    }
    expect(led, isNotNull);
    expect(led!.nation, player.id);
  });

  test('AnArmyWithoutACommanderStaysWithoutOne', () {
    final Simulation simulation = world(505);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.treasury = 5000;
    player.manpower = 500;

    final CommandResult result = simulation.apply(SimCommand(
      CommandType.recruitArmy,
      player.id,
      simulation.world.tick,
      provinceId: player.capitalProvince,
      amount: 10,
      textId: 0,
    ));

    expect(result.outcome, CommandOutcome.accepted);
    final Army last = simulation.world.armies.last;
    expect(last.generalId, -1);
  });
}
