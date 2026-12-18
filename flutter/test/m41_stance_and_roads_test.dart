// M41 from the C# suite: the options on the move card are orders, not decorations. A
// stance changes what an army is worth in a fight and where it can refuel, and
// turning the roads off really makes the march slower. Ported case for case from
// M41_StanceAndRoadsTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/stance_system.dart';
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

  Simulation newSimulation([int seed = 410]) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('AStanceChangesWhatAnArmyIsWorthInAFight', () {
    // defensive holds, aggressive pushes, foraging and retreating give ground away
    expect(StanceSystem.powerMultiplier(ArmyStance.defensive, true), greaterThan(1.0));
    expect(StanceSystem.powerMultiplier(ArmyStance.defensive, false), lessThan(1.0));
    expect(StanceSystem.powerMultiplier(ArmyStance.aggressive, false), greaterThan(1.0));
    expect(StanceSystem.powerMultiplier(ArmyStance.aggressive, true), lessThan(1.0));
    expect(StanceSystem.powerMultiplier(ArmyStance.foraging, true), closeTo(0.90, 0.001));
    expect(StanceSystem.powerMultiplier(ArmyStance.foraging, false), closeTo(0.90, 0.001));
  });

  test('AForagingArmyRefuelsOffItsOwnGroundAndOthersDoNot', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final Army army = world.armiesOf(world.nations[world.playerNation].id)[0];
    // somewhere the army's nation does not control, standing still and nearly dry
    int foreign = -1;
    for (int i = 0; i < world.provinces.length && foreign < 0; i++) {
      if (world.provinces[i].controller != army.nation && world.provinces[i].controller != 0) {
        foreign = i;
      }
    }
    expect(foreign >= 0, isTrue);
    army.provinceId = foreign;
    army.moveTarget = -1;
    army.moveProgress = 0;
    army.fuel = 10;
    army.stance = ArmyStance.defensive;
    simulation.advanceTo(world.tick + 1, false);
    expect(army.fuel, 10);

    army.stance = ArmyStance.foraging;
    simulation.advanceTo(world.tick + 1, false);
    expect(army.fuel, greaterThan(10));
  });

  test('RoadsCanBeTurnedOffAndTheFlagSurvivesASave', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final Army army = world.armiesOf(world.nations[world.playerNation].id)[0];
    expect(army.useRoads, isTrue);

    expect(
        simulation
            .apply(SimCommand(CommandType.setRoads, army.nation, world.tick, armyId: army.id, amount: 0))
            .outcome,
        CommandOutcome.accepted);
    expect(army.useRoads, isFalse);

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    final Army again = loaded.armyById(army.id)!;
    expect(again, isNotNull);
    expect(again.useRoads, isFalse);
  });
}
