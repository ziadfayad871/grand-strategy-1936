// M47 from the C# suite: a man whose loyalty runs out takes an offer. A general
// crosses with his army, a minister sells what he knows, and a gift buys loyalty
// back at a real price. Ported case for case from M47_BetrayalTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/politics/betrayal.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  General? firstGeneralOf(WorldState world, int nation) {
    for (int g = 0; g < world.generals.length; g++) {
      if (world.generals[g].nation == nation) return world.generals[g];
    }
    return null;
  }

  test('AGeneralAtTheEdgeCrossesWithHisArmy', () {
    final Simulation simulation = newSimulation(701);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final General general = firstGeneralOf(world, player.id)!;
    expect(general, isNotNull);
    // the general is put in command of the player's first army, so the defection
    // has men to take with it
    Army? army;
    for (int a = 0; a < world.armies.length; a++) {
      if (world.armies[a].nation == player.id) {
        army = world.armies[a];
        break;
      }
    }
    expect(army, isNotNull);
    army!.generalId = general.id;
    // a war and a man with nothing left to lose
    player.atWarWith.add(2);
    general.loyalty = 0;
    final int before = army.nation;

    for (int month = 0; month < 60 && army.nation == before; month++) {
      Betrayal.monthly(simulation);
    }

    expect(army.nation, isNot(before));
    expect(general.nation, army.nation);
  });

  test('AGeneralWithNoWarToGoToStays', () {
    final Simulation simulation = newSimulation(702);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final General general = firstGeneralOf(world, player.id)!;
    player.atWarWith.clear();
    general.loyalty = 0;
    final int before = general.nation;

    for (int month = 0; month < 60; month++) {
      Betrayal.monthly(simulation);
    }

    expect(general.nation, before);
  });

  test('AMinisterWhoSellsOutCostsTheTreasuryAndStability', () {
    final Simulation simulation = newSimulation(703);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 1000;
    player.stability = 80;
    player.ministers[0].loyalty = 0;
    final int treasury = player.treasury;
    final int stability = player.stability;

    for (int month = 0; month < 60 && player.treasury == treasury; month++) {
      Betrayal.monthly(simulation);
    }

    expect(player.treasury, lessThan(treasury));
    expect(player.stability, lessThan(stability));
    expect(player.ministers[0].loyalty, greaterThan(0));
  });

  test('AGiftBuysLoyaltyAndCostsMoney', () {
    final Simulation simulation = newSimulation(704);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final General general = firstGeneralOf(world, player.id)!;
    general.loyalty = 10;
    player.treasury = 500;

    final CommandResult result = Betrayal.gift(
        simulation,
        SimCommand(CommandType.giftCharacter, player.id, 0, amount: 2, textId: general.id),
        player);

    expect(result.outcome, CommandOutcome.accepted);
    expect(general.loyalty, 10 + Betrayal.giftLoyalty);
    expect(player.treasury, 500 - Betrayal.giftCost);
  });

  test('AGiftWithNoMoneyIsRefused', () {
    final Simulation simulation = newSimulation(705);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 0;
    player.ministers[0].loyalty = 5;

    final CommandResult result = Betrayal.gift(
        simulation, SimCommand(CommandType.giftCharacter, player.id, 0, amount: 1, textId: 0), player);

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(player.ministers[0].loyalty, 5);
  });

  test('TheRiskCountFollowsTheLoyalty', () {
    final Simulation simulation = newSimulation(706);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    for (int m = 0; m < player.ministers.length; m++) {
      player.ministers[m].loyalty = 90;
    }
    for (int g = 0; g < world.generals.length; g++) {
      if (world.generals[g].nation == player.id) world.generals[g].loyalty = 90;
    }
    expect(Betrayal.atRisk(world, player.id), 0);

    player.ministers[0].loyalty = 5;
    expect(Betrayal.atRisk(world, player.id), 1);
  });
}
