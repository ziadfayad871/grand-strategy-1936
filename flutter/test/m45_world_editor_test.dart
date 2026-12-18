// M45 from the C# suite: the world editor changes the world the simulation runs on.
// Ownership, people and wealth are real state, counted by the next tick and kept in
// the save. Ported case for case from M45_WorldEditorTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/production_system.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/world_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  int firstProvinceOf(WorldState world, int nation) {
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].owner == nation) return p;
    }
    return -1;
  }

  test('AProvinceCanChangeHands', () {
    final Simulation simulation = newSimulation(501);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int other = player == 2 ? 3 : 2;
    final int province = firstProvinceOf(world, other);
    expect(province >= 0, isTrue);
    final int before = world.countProvincesOf(player);

    final CommandResult result = WorldEditor.setOwner(
        simulation,
        SimCommand(CommandType.setProvinceOwner, player, 0, provinceId: province, amount: player),
        world.nations[player]);

    expect(result.outcome, CommandOutcome.accepted);
    expect(world.provinces[province].owner, player);
    expect(world.provinces[province].controller, player);
    expect(world.countProvincesOf(player), before + 1);
  });

  test('AnImpossibleOwnerIsRejectedAndChangesNothing', () {
    final Simulation simulation = newSimulation(502);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int province = firstProvinceOf(world, player);
    final int before = world.provinces[province].owner;

    final CommandResult result = WorldEditor.setOwner(
        simulation,
        SimCommand(CommandType.setProvinceOwner, player, 0, provinceId: province, amount: 250),
        world.nations[player]);

    expect(result.outcome, isNot(CommandOutcome.accepted));
    expect(world.provinces[province].owner, before);
  });

  test('PeopleAndWealthAreSetAndThenCountedByTheSimulation', () {
    final Simulation simulation = newSimulation(503);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int province = firstProvinceOf(world, player);

    WorldEditor.setStats(
        simulation,
        SimCommand(CommandType.setProvinceStats, player, 0,
            provinceId: province, amount: 90, textId: 12000),
        world.nations[player]);

    expect(world.provinces[province].population, 12000);
    expect(world.provinces[province].wealth, 90);

    // the number the editor set is the number the economy uses
    final double water = ProductionSystem.waterOutput(simulation, world.provinces[province]);
    expect(water, greaterThan(0));
  });

  test('AStatOutsideTheRangeIsRejected', () {
    final Simulation simulation = newSimulation(504);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final int province = firstProvinceOf(world, player);
    final int before = world.provinces[province].population;

    final CommandResult result = WorldEditor.setStats(
        simulation,
        SimCommand(CommandType.setProvinceStats, player, 0,
            provinceId: province, amount: WorldEditor.maxWealth + 1, textId: 5000),
        world.nations[player]);

    expect(result.outcome, isNot(CommandOutcome.accepted));
    expect(world.provinces[province].population, before);
  });

  test('TheEditedWorldSurvivesASaveAndLoad', () {
    final Simulation original = newSimulation(505);
    final WorldState world = original.world;
    final int player = world.playerNation;
    final int other = player == 2 ? 3 : 2;
    final int province = firstProvinceOf(world, other);
    WorldEditor.setOwner(
        original,
        SimCommand(CommandType.setProvinceOwner, player, 0, provinceId: province, amount: player),
        world.nations[player]);

    final Simulation restored = Simulation.load(original.save(), map, SimulationConfig());

    expect(restored.world.provinces[province].owner, player);
    expect(restored.save(), original.save());
  });
}
