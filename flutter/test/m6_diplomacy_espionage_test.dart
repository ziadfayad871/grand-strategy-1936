// M6 from the C# suite: war, peace, broken treaties, tribute and covert work.
// Ported case for case from src/GrandStrategy.Sim.Tests/M6_DiplomacyEspionageTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/diplomacy_system.dart';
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

  Simulation newSimulation({int seed = 1936}) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  int neighbour(WorldState world, int not) {
    for (int i = 1; i < world.nations.length; i++) {
      if (i != not) return i;
    }
    return 0;
  }

  int foreignProvince(WorldState world, int nation) {
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller != nation) return i;
    }
    return -1;
  }

  test('WarThenPeace_EndsTheWarAndRecordsTheTreaty', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int enemy = neighbour(world, player);

    expect(
        simulation
            .apply(SimCommand(CommandType.declareWar, player, world.tick, targetNation: enemy))
            .accepted,
        isTrue);
    expect(world.nations[player].atWarWith, contains(enemy));
    expect(world.nations[enemy].atWarWith, contains(player));

    DiplomacySystem.signPeace(simulation, player, enemy);

    expect(world.nations[player].atWarWith, isNot(contains(enemy)));
    expect(world.nations[enemy].atWarWith, isNot(contains(player)));
    expect(world.events.ofType(EventType.peaceSigned), isNotEmpty);
    expect(world.treaties, isNotEmpty);
  });

  test('BreakingAPeaceTreaty_StartsTheWarAgainAndCostsReputation', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int enemy = neighbour(world, player);

    simulation.apply(SimCommand(CommandType.declareWar, player, world.tick, targetNation: enemy));
    DiplomacySystem.signPeace(simulation, player, enemy);
    final int breaksBefore = world.nations[player].treatyBreaks;

    final CommandResult broken =
        simulation.apply(SimCommand(CommandType.breakTreaty, player, world.tick, targetNation: enemy));

    expect(broken.accepted, isTrue);
    expect(world.nations[player].treatyBreaks, greaterThan(breaksBefore),
        reason: 'breaking a treaty must be recorded against the breaker');
    expect(world.events.ofType(EventType.treatyBroken), isNotEmpty);
    expect(world.nations[enemy].grievances[player], greaterThanOrEqualTo(90),
        reason: 'the victim must remember it');
    expect(world.nations[player].atWarWith, isNot(contains(enemy)));
    expect(world.treaties.where((dynamic t) => t.isBroken == true).length, 1);
  });

  test('TributeMovesMoneyAndEasesGrievances', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int other = neighbour(world, player);
    world.nations[player].treasury = 500;
    world.nations[other].treasury = 10;
    final int grievanceBefore = world.nations[other].grievances[player];

    final CommandResult paid = simulation.apply(
        SimCommand(CommandType.offerTribute, player, world.tick, targetNation: other, amount: 100));

    expect(paid.accepted, isTrue);
    expect(world.nations[player].treasury, 400);
    expect(world.nations[other].treasury, 110);
    expect(world.nations[other].grievances[player], lessThanOrEqualTo(grievanceBefore));
    expect(world.events.ofType(EventType.tributePaid), isNotEmpty);
  });

  test('FundingRebels_CostsMoneyAndRaisesUnrestAbroad', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState nation = world.nations[player];
    nation.treasury = 200;
    final int provinceId = foreignProvince(world, player);
    expect(provinceId, greaterThanOrEqualTo(0));
    final int unrestBefore = world.provinces[provinceId].unrest;

    final CommandResult result =
        simulation.apply(SimCommand(CommandType.fundRebels, player, world.tick, provinceId: provinceId));

    expect(result.accepted, isTrue);
    expect(nation.treasury, 175);
    expect(world.provinces[provinceId].unrest, greaterThan(unrestBefore));
    expect(world.events.ofType(EventType.rebelFunded), isNotEmpty);
  });

  test('FundingRebelsInYourOwnProvince_IsRefused', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    world.nations[player].treasury = 200;
    int own = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller == player) {
        own = i;
        break;
      }
    }
    expect(own, greaterThanOrEqualTo(0));

    final CommandResult result =
        simulation.apply(SimCommand(CommandType.fundRebels, player, world.tick, provinceId: own));
    expect(result.accepted, isFalse);
    expect(world.nations[player].treasury, 200);
  });

  test('ASpyMissionCostsItsBudget_AndEndsEitherWay', () {
    final Simulation simulation = newSimulation(seed: 77);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    world.nations[player].treasury = 100;
    final int target = foreignProvince(world, player);

    final CommandResult result = simulation.apply(
        SimCommand(CommandType.runSpyMission, player, world.tick, provinceId: target));

    expect(result.accepted, isTrue);
    expect(world.nations[player].treasury, 85);
    final int outcomes =
        world.events.ofType(EventType.spySucceeded).length + world.events.ofType(EventType.spyExposed).length;
    expect(outcomes, 1);
  });
}
