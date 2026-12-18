// M21 from the C# suite: several provinces can be picked at once, one building
// order reaches all of them, and the selection is part of the saved world.
// Ported case for case from M21_BatchBuildTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/save_codec.dart';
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

  int ownedProvince(Simulation simulation, NationState nation, [int skip = -1]) {
    final WorldState world = simulation.world;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller == nation.id && i != skip) return i;
    }
    throw StateError('no province');
  }

  CommandResult toggle(Simulation simulation, NationState nation, int provinceId) => simulation.apply(
      SimCommand(CommandType.toggleSelectProvince, nation.id, simulation.world.tick, provinceId: provinceId));

  test('PickingTheSameProvinceTwiceDropsItAgain', () {
    final Simulation simulation = newSimulation(61);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final int province = ownedProvince(simulation, player);

    expect(toggle(simulation, player, province).outcome, CommandOutcome.accepted);
    expect(simulation.world.selectedProvinces.length, 1);
    expect(toggle(simulation, player, province).outcome, CommandOutcome.accepted);
    expect(simulation.world.selectedProvinces, isEmpty);
  });

  test('AProvinceYouDoNotHoldCannotBePicked', () {
    final Simulation simulation = newSimulation(62);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    int foreign = -1;
    for (int i = 0; i < simulation.world.provinces.length; i++) {
      if (simulation.world.provinces[i].controller != player.id) {
        foreign = i;
        break;
      }
    }
    expect(foreign, greaterThanOrEqualTo(0));

    expect(toggle(simulation, player, foreign).outcome, CommandOutcome.rejectedNotAllowed);
    expect(simulation.world.selectedProvinces, isEmpty);
  });

  test('OneOrderBuildsInEveryPickedProvinceAndChargesForEach', () {
    final Simulation simulation = newSimulation(63);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final int first = ownedProvince(simulation, player);
    final int second = ownedProvince(simulation, player, first);
    simulation.world.provinces[first].building = 0;
    simulation.world.provinces[second].building = 0;
    player.treasury = 1000;
    toggle(simulation, player, first);
    toggle(simulation, player, second);

    final BuildingSpec farm = Buildings.of(BuildingKind.farm)!;
    final CommandResult result = simulation.apply(SimCommand(
      CommandType.batchBuild,
      player.id,
      simulation.world.tick,
      amount: BuildingKind.farm,
    ));

    expect(result.outcome, CommandOutcome.accepted);
    expect(simulation.world.provinces[first].building, BuildingKind.farm);
    expect(simulation.world.provinces[second].building, BuildingKind.farm);
    expect(player.treasury, 1000 - farm.cost * 2);
  });

  test('AProvinceThatAlreadyHasABuildingIsSkippedNotFailed', () {
    final Simulation simulation = newSimulation(64);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final int busy = ownedProvince(simulation, player);
    final int free = ownedProvince(simulation, player, busy);
    simulation.world.provinces[busy].building = BuildingKind.farm;
    simulation.world.provinces[busy].buildProgress = 20;
    simulation.world.provinces[free].building = 0;
    player.treasury = 1000;
    toggle(simulation, player, busy);
    toggle(simulation, player, free);

    final CommandResult result = simulation.apply(SimCommand(
      CommandType.batchBuild,
      player.id,
      simulation.world.tick,
      amount: BuildingKind.market,
    ));

    expect(result.outcome, CommandOutcome.accepted);
    expect(simulation.world.provinces[free].building, BuildingKind.market);
    expect(simulation.world.provinces[busy].buildProgress, 20);
  });

  test('WithoutMoneyNotOneProvinceIsBuiltIn', () {
    final Simulation simulation = newSimulation(65);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final int province = ownedProvince(simulation, player);
    simulation.world.provinces[province].building = 0;
    player.treasury = 0;
    toggle(simulation, player, province);

    final CommandResult result = simulation.apply(SimCommand(
      CommandType.batchBuild,
      player.id,
      simulation.world.tick,
      amount: BuildingKind.farm,
    ));

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(simulation.world.provinces[province].building, 0);
  });

  test('TheSelectionSurvivesASave', () {
    final Simulation simulation = newSimulation(66);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final int province = ownedProvince(simulation, player);
    toggle(simulation, player, province);

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(loaded.selectedProvinces.length, 1);
    expect(loaded.selectedProvinces[0], province);
  });
}
