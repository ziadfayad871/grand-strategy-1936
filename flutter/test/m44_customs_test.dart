// M44 from the C# suite: ports and customs. The tariff is the player's lever, the
// money is real, a high tariff feeds the smugglers, and the setting survives a
// save. Ported case for case from M44_CustomsTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/economy/customs.dart';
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

  /// Puts a port on a coastal province the player holds, which is what a customs
  /// house needs.
  int giveThePlayerAPort(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller != world.playerNation) continue;
      if (!simulation.map.provinces[p].isCoastal) continue;
      world.provinces[p].building = BuildingKind.port;
      world.provinces[p].buildProgress = 100;
      return p;
    }
    return -1;
  }

  test('APortCollectsMoreWhenTheTariffIsHigher', () {
    final Simulation simulation = newSimulation(401);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int port = giveThePlayerAPort(simulation);
    expect(port >= 0, isTrue);
    world.provinces[port].wealth = 80;

    player.tariffRate = 10;
    final double low = Customs.revenue(world, player, simulation.map);
    player.tariffRate = 30;
    final double high = Customs.revenue(world, player, simulation.map);

    expect(low, greaterThan(0));
    expect(high, greaterThan(low));
    expect(high, closeTo(low * 3, 0.0001));
  });

  test('AHighTariffCostsOrderInThePortProvinces', () {
    final Simulation simulation = newSimulation(402);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int port = giveThePlayerAPort(simulation);
    world.provinces[port].unrest = 10;

    player.tariffRate = Customs.smugglingThreshold;
    Customs.monthly(world, simulation.map);
    expect(world.provinces[port].unrest, 10);

    player.tariffRate = Customs.smugglingThreshold + 15;
    Customs.monthly(world, simulation.map);
    expect(world.provinces[port].unrest, greaterThan(10));
  });

  test('TheTariffSurvivesASaveAndLoad', () {
    final Simulation original = newSimulation(403);
    final NationState player = original.world.nations[original.world.playerNation];
    player.tariffRate = 33;

    final Simulation restored =
        Simulation.load(original.save(), map, SimulationConfig());

    expect(restored.world.nations[restored.world.playerNation].tariffRate, 33);
    expect(restored.save(), original.save());
  });

  test('TheCommandOnlyAcceptsARealTariff', () {
    final Simulation simulation = newSimulation(404);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];

    final CommandResult rejected = Customs.setTariff(simulation,
        SimCommand(CommandType.setTariff, player.id, 0, amount: Customs.maxTariff + 1), player);
    expect(rejected.outcome, isNot(CommandOutcome.accepted));
    expect(player.tariffRate, Customs.defaultTariff);

    final CommandResult accepted = Customs.setTariff(
        simulation, SimCommand(CommandType.setTariff, player.id, 0, amount: 20), player);
    expect(accepted.outcome, CommandOutcome.accepted);
    expect(player.tariffRate, 20);
  });
}
