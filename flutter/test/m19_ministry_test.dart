// M19 from the C# suite: the cabinet is paid for, its competence changes a number
// the simulation computes, and it survives a save. Ported case for case from
// M19_MinistryTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/ministry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('ANewCabinetStartsWithFourPosts', () {
    final Simulation simulation = newSimulation(41);
    final NationState nation = simulation.world.nations[simulation.world.playerNation];
    expect(nation.ministers.length, Ministries.count);
    for (final Minister? minister in nation.ministers) {
      expect(minister, isNotNull);
      expect(minister!.competence, inInclusiveRange(0, 100));
    }
  });

  test('AppointingAMinisterCostsTreasuryAndReplacesThePost', () {
    final Simulation simulation = newSimulation(42);
    final NationState nation = simulation.world.nations[simulation.world.playerNation];
    nation.treasury = 300;
    nation.ministers[Portfolio.finance] = Minister(10, 10);

    final CommandResult result = simulation.apply(SimCommand(
      CommandType.appointMinister,
      nation.id,
      simulation.world.tick,
      amount: Portfolio.finance,
    ));

    expect(result.outcome, CommandOutcome.accepted);
    expect(nation.treasury, 300 - Ministries.appointCost);
    expect(nation.ministers[Portfolio.finance]!.competence, greaterThanOrEqualTo(20));
  });

  test('WithoutMoneyNobodyIsAppointed', () {
    final Simulation simulation = newSimulation(43);
    final NationState nation = simulation.world.nations[simulation.world.playerNation];
    nation.treasury = Ministries.appointCost - 1;
    final Minister? before = nation.ministers[Portfolio.defence];

    final CommandResult result = simulation.apply(SimCommand(
      CommandType.appointMinister,
      nation.id,
      simulation.world.tick,
      amount: Portfolio.defence,
    ));

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(identical(before, nation.ministers[Portfolio.defence]), isTrue);
  });

  test('ACompetentFinanceMinisterMultipliesTheTax', () {
    expect(Ministries.competenceMultiplier(100), greaterThan(1.2));
    expect(Ministries.competenceMultiplier(50), closeTo(1.0, 0.001));
    expect(Ministries.competenceMultiplier(0), lessThan(0.8));
  });

  test('TheCabinetSurvivesASave', () {
    final Simulation simulation = newSimulation(44);
    final NationState nation = simulation.world.nations[simulation.world.playerNation];
    nation.ministers[Portfolio.foreign] = Minister(77, 66);

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(loaded.nations[nation.id].ministers[Portfolio.foreign]!.competence, 77);
    expect(loaded.nations[nation.id].ministers[Portfolio.foreign]!.loyalty, 66);
  });
}
