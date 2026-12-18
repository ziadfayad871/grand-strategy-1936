// M24 from the C# suite: armour and aircraft are bought for one army, need military
// industry behind them, multiply what the men can do, and survive a save. Ported
// case for case from M24_ArmamentTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/military/combat_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/armament.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  /// A world with a rich player and its first army, as the C# fixture builds it.
  (Simulation, NationState, Army, int) setup(int seed) {
    final Simulation simulation = Simulation.createNew(map, seed, SimulationConfig(), 1);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    player.treasury = 1000;
    for (final Army army in simulation.world.armies) {
      if (army.nation == player.id) return (simulation, player, army, army.provinceId);
    }
    throw StateError('the player has no army');
  }

  void giveIndustry(Simulation simulation, NationState player) {
    for (final ProvinceState province in simulation.world.provinces) {
      if (province.controller != player.id) continue;
      province.building = BuildingKind.militaryIndustry;
      province.buildProgress = 100;
      return;
    }
    fail('the player holds no province to put a factory in');
  }

  test('WithoutMilitaryIndustryNothingIsBought', () {
    final (Simulation simulation, NationState player, Army army, int _) = setup(91);

    final CommandResult result = simulation.apply(SimCommand(CommandType.buyTanks, player.id,
        simulation.world.tick, armyId: army.id));

    expect(result.outcome, CommandOutcome.rejectedNotAllowed);
    expect(army.tanks, 0);
    expect(player.treasury, 1000);
  });

  test('ATankCostsItsPriceAndRaisesTheArmysPower', () {
    final (Simulation simulation, NationState player, Army army, int province) = setup(92);
    giveIndustry(simulation, player);
    final ProvinceState provinceState = simulation.world.provinces[province];
    final double before = CombatSystem.estimatePower(simulation, army, provinceState, false);

    final CommandResult result = simulation.apply(SimCommand(CommandType.buyTanks, player.id,
        simulation.world.tick, armyId: army.id));

    expect(result.outcome, CommandOutcome.accepted);
    expect(army.tanks, 1);
    expect(player.treasury, 1000 - Armament.tankCost);
    final double after = CombatSystem.estimatePower(simulation, army, provinceState, false);
    expect(after, greaterThan(before), reason: 'a tank makes the same men hit harder');
    expect(army.equipmentMultiplier, closeTo(1.02, 0.001));
  });

  test('APlaneIsWorthMoreThanATank', () {
    final (Simulation simulation, NationState player, Army army, int _) = setup(93);
    giveIndustry(simulation, player);

    expect(
        simulation
            .apply(SimCommand(CommandType.buyPlanes, player.id, simulation.world.tick, armyId: army.id))
            .outcome,
        CommandOutcome.accepted);

    expect(army.planes, 1);
    expect(player.treasury, 1000 - Armament.planeCost);
    expect(army.equipmentMultiplier, closeTo(1.05, 0.001));
  });

  test('WithoutMoneyNothingIsBought', () {
    final (Simulation simulation, NationState player, Army army, int _) = setup(94);
    giveIndustry(simulation, player);
    player.treasury = Armament.planeCost - 1;

    final CommandResult result = simulation.apply(SimCommand(CommandType.buyPlanes, player.id,
        simulation.world.tick, armyId: army.id));

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(army.planes, 0);
  });

  test('AnArmyCannotBeArmedPastItsCeiling', () {
    final (Simulation simulation, NationState player, Army army, int _) = setup(95);
    giveIndustry(simulation, player);
    army.tanks = Armament.maxTanks;

    final CommandResult result = simulation.apply(SimCommand(CommandType.buyTanks, player.id,
        simulation.world.tick, armyId: army.id));

    expect(result.outcome, CommandOutcome.rejectedNotAllowed);
    expect(army.tanks, Armament.maxTanks);
  });

  test('EquipmentSurvivesASave', () {
    final (Simulation simulation, NationState _, Army army, int __) = setup(96);
    army.tanks = 7;
    army.planes = 3;

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    final Army? restored = loaded.armyById(army.id);

    expect(restored, isNotNull);
    expect(restored!.tanks, 7);
    expect(restored.planes, 3);
  });
}
