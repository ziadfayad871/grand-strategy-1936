// M40 from the C# suite: the press runs on the state. A story appears only when the
// numbers that cause it do, it costs stability every month, and the government's two
// answers both cost something real. Ported case for case from M40_PressTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/politics/press_system.dart';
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

  test('AQuietCountryHasNoStory', () {
    final Simulation simulation = newSimulation(91);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.taxRate = 30;
    player.warExhaustion = 0;

    PressSystem.recompute(world, player);

    expect(PressSystem.forNation(world, player.id), isEmpty);
  });

  test('HighTaxesPutPricesOnTheFrontPage', () {
    final Simulation simulation = newSimulation(92);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.taxRate = 70;

    PressSystem.recompute(world, player);

    final List<PressItem> stories = PressSystem.forNation(world, player.id);
    expect(stories.any((PressItem s) => s.kind == PressSystem.prices), isTrue);
  });

  test('EveryStoryCostsAStabilityAMonth', () {
    final Simulation simulation = newSimulation(93);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.taxRate = 70;
    player.stability = 60;

    PressSystem.monthly(world);

    expect(player.stability, lessThan(60));
  });

  test('AddressingTheCountryCostsMoneyAndClearsThePage', () {
    final Simulation simulation = newSimulation(94);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.taxRate = 70;
    player.treasury = 500;
    PressSystem.recompute(world, player);
    final int before = player.stability;

    final CommandResult result =
        simulation.apply(SimCommand(CommandType.addressPress, player.id, 0));

    expect(result.outcome, CommandOutcome.accepted);
    expect(player.treasury, 500 - PressSystem.addressCost);
    expect(player.stability, before + PressSystem.addressStability);
    expect(PressSystem.forNation(world, player.id), isEmpty);
  });

  test('MuzzlingCostsTheCountryItsName', () {
    final Simulation simulation = newSimulation(95);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.taxRate = 70;
    player.treasury = 500;
    PressSystem.recompute(world, player);
    final double before = player.reputationScore();

    final CommandResult result =
        simulation.apply(SimCommand(CommandType.muzzlePress, player.id, 0));

    expect(result.outcome, CommandOutcome.accepted);
    expect(player.pressMuzzles, 1);
    expect(player.reputationScore(), lessThan(before));
    expect(PressSystem.forNation(world, player.id), isEmpty);
  });
}
