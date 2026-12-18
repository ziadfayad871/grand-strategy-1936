// M41 from the C# suite: the central bank. Prices walk toward what the rate and
// the deficit set, running prices take a cut of the money the treasury collects,
// and the lever itself is the player's. Ported case for case from
// M41_CentralBankTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/central_bank.dart';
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

  test('ARateAboveNeutralPullsPricesDown', () {
    final Simulation simulation = newSimulation(101);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.interestRate = 14;
    player.inflation = 20;

    CentralBank.monthly(simulation.world);

    expect(player.inflation, lessThan(20));
  });

  test('DeficitSpendingPushesPricesUp', () {
    final Simulation simulation = newSimulation(102);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.interestRate = CentralBank.neutralRate;
    player.inflation = 0;
    player.treasury = -500;

    CentralBank.monthly(simulation.world);

    expect(player.inflation, greaterThan(0));
  });

  test('RunningPricesEatTheIncomeTheTreasuryCollects', () {
    final Simulation simulation = newSimulation(103);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.inflation = 0;
    final double clean = CentralBank.incomeMultiplier(world, player.id);
    player.inflation = 20;
    final double inflated = CentralBank.incomeMultiplier(world, player.id);

    expect(clean, closeTo(1.0, 0.001));
    expect(inflated, closeTo(0.9, 0.001));
  });

  test('HighInflationCostsAStabilityAMonth', () {
    final Simulation simulation = newSimulation(104);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.interestRate = 0;
    player.inflation = 30;
    player.stability = 60;

    CentralBank.monthly(simulation.world);

    expect(player.stability, 59);
  });

  test('TheRateIsThePlayersAndOnlyWithinTheBand', () {
    final Simulation simulation = newSimulation(105);
    final NationState player = simulation.world.nations[simulation.world.playerNation];

    final CommandResult accepted =
        simulation.apply(SimCommand(CommandType.setInterestRate, player.id, 0, amount: 12));
    expect(accepted.accepted, isTrue);
    expect(player.interestRate, 12);

    final CommandResult refused =
        simulation.apply(SimCommand(CommandType.setInterestRate, player.id, 0, amount: 30));
    expect(refused.accepted, isFalse);
    expect(player.interestRate, 12);
  });
}
