// M50 from the C# suite: events and decision cards. A card lands, every answer
// moves real state, and an unanswered card is dropped after its months are up.
// Ported case for case from M50_DecisionCardTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/narrative/decision_cards.dart';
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

  void dealACard(Simulation simulation, int cardId) {
    simulation.world.pendingCard = cardId;
    simulation.world.pendingCardSince = simulation.world.tick;
  }

  test('ACardLandsAfterTheQuietMonths', () {
    final Simulation simulation = newSimulation(1001);
    final WorldState world = simulation.world;
    world.lastCardTick = 0;
    world.pendingCard = 0;

    for (int month = 0; month < 6 && world.pendingCard == 0; month++) {
      // a month has to pass for the card to be due
      world.tick += simulation.config.economyTicks;
      DecisionCards.monthly(simulation);
    }

    expect(world.pendingCard, isNot(0));
    expect(DecisionCards.byId(world.pendingCard), isNotNull);
  });

  test('AnsweringMovesTheStateAndClearsTheDesk', () {
    final Simulation simulation = newSimulation(1002);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 1000;
    player.stability = 60;
    int province = -1;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == player.id) {
        province = p;
        break;
      }
    }
    world.provinces[province].literacy = 20;
    // village schools: fund them costs 70 and raises literacy by 3
    dealACard(simulation, 3);

    final CommandResult result = DecisionCards.answer(
        simulation, SimCommand(CommandType.answerCard, player.id, 0), player);

    expect(result.outcome, CommandOutcome.accepted);
    expect(player.treasury, 930);
    expect(world.provinces[province].literacy, 23);
    expect(world.pendingCard, 0);
  });

  test('AnAnswerThatCannotBePaidIsRefusedAndTheCardStays', () {
    final Simulation simulation = newSimulation(1003);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 10;
    dealACard(simulation, 3);

    final CommandResult result = DecisionCards.answer(
        simulation, SimCommand(CommandType.answerCard, player.id, 0), player);

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(world.pendingCard, 3);
    expect(player.treasury, 10);
  });

  test('AnAnswerThatDoesNotExistIsRefused', () {
    final Simulation simulation = newSimulation(1004);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    dealACard(simulation, 1);

    final CommandResult result = DecisionCards.answer(
        simulation, SimCommand(CommandType.answerCard, player.id, 0, amount: 9), player);

    expect(result.outcome, isNot(CommandOutcome.accepted));
    expect(world.pendingCard, 1);
  });

  test('AnUnansweredCardIsDropped', () {
    final Simulation simulation = newSimulation(1005);
    final WorldState world = simulation.world;
    dealACard(simulation, 2);
    world.pendingCardSince =
        world.tick - (DecisionCards.expiryMonths + 1) * simulation.config.economyTicks;

    DecisionCards.monthly(simulation);

    expect(world.pendingCard, 0);
  });
}
