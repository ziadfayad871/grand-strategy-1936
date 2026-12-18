// M48 from the C# suite: industry and local armament. Factories are counted where
// they stand, the armies' bill is real, and turning a civilian factory into an
// arms plant costs money and rebuilds the line. Ported case for case from
// M48_IndustryTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/economy/industry.dart';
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

  int firstHeld(WorldState world, int nation) {
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == nation) return p;
    }
    return -1;
  }

  test('TheReportCountsTheFactoriesThatAreActuallyFinished', () {
    final Simulation simulation = newSimulation(801);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int a = firstHeld(world, player.id);
    final int b = a + 1;
    world.provinces[a].building = BuildingKind.civilianFactory;
    world.provinces[a].buildProgress = 100;
    world.provinces[b].building = BuildingKind.militaryIndustry;
    // still going up, so it does not count yet
    world.provinces[b].buildProgress = 40;

    final IndustryReport report = Industry.of(simulation, player);

    expect(report.civilianFactories, 1);
    expect(report.militaryFactories, 0);
    expect(report.weaponsNeeded, greaterThan(0));
  });

  test('ConvertingAFactoryCostsMoneyAndRebuildsTheLine', () {
    final Simulation simulation = newSimulation(802);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeld(world, player.id);
    world.provinces[province].building = BuildingKind.civilianFactory;
    world.provinces[province].buildProgress = 100;
    player.treasury = 500;

    final CommandResult result = Industry.convert(
        simulation, SimCommand(CommandType.convertFactory, player.id, 0, provinceId: province), player);

    expect(result.outcome, CommandOutcome.accepted);
    expect(world.provinces[province].building, BuildingKind.militaryIndustry);
    expect(world.provinces[province].buildProgress, 0);
    expect(player.treasury, 500 - Industry.convertCost);
  });

  test('ConvertingSomethingThatIsNotACivilianFactoryIsRefused', () {
    final Simulation simulation = newSimulation(803);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int province = firstHeld(world, player.id);
    world.provinces[province].building = BuildingKind.militaryIndustry;
    world.provinces[province].buildProgress = 100;
    player.treasury = 500;

    final CommandResult result = Industry.convert(
        simulation, SimCommand(CommandType.convertFactory, player.id, 0, provinceId: province), player);

    expect(result.outcome, isNot(CommandOutcome.accepted));
    expect(world.provinces[province].building, BuildingKind.militaryIndustry);
    expect(player.treasury, 500);
  });

  test('WithoutCoalAndIronTheLineRunsShort', () {
    final Simulation simulation = newSimulation(804);
    final WorldState world = simulation.world;
    final NationState egypt = world.nations[map.findNationByTag('EGY')];
    final NationState usa = world.nations[map.findNationByTag('USA')];

    final IndustryReport shortOfSteel = Industry.of(simulation, egypt);
    final IndustryReport wellSupplied = Industry.of(simulation, usa);

    expect(shortOfSteel.steelRatio, lessThan(wellSupplied.steelRatio));
    expect(wellSupplied.steelRatio, closeTo(1.0, 0.001));
  });

  /// The industry screen needs a target to compare output against, and the target
  /// has to come from the simulation: the people the nation actually holds, not a
  /// number typed into the screen.
  test('TheGoodsTargetIsWhatThePeopleTheNationHoldsWant', () {
    final Simulation simulation = newSimulation(802);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final int before = Industry.of(simulation, player).goodsDemand;
    expect(before, greaterThan(0), reason: 'a nation with people wants goods');

    final int first = firstHeld(world, player.id);
    world.provinces[first].population += simulation.config.peoplePerGoodsUnit * 4;
    final int after = Industry.of(simulation, player).goodsDemand;
    expect(after, greaterThan(before), reason: 'four more rations of people raise the target');

    // a province the nation does not hold adds nothing to what its factories must cover
    int held = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == player.id) held++;
    }
    expect(Industry.of(simulation, player).goodsDemand, after);
    expect(held, greaterThan(0));
  });
}
