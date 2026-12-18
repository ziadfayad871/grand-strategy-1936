// M17 from the C# suite: the form of government is a paid decision with
// consequences, and it survives a save. Ported case for case from
// M17_GovernmentTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/government.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  CommandResult set(Simulation simulation, int actor, int kind) => simulation.apply(
      SimCommand(CommandType.setGovernment, actor, simulation.world.tick, amount: kind));

  test('ChangingTheFormCostsTreasuryAndShakesStability', () {
    final Simulation simulation = newSimulation(31);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState nation = world.nations[player];
    nation.treasury = 500;
    nation.stability = 70;

    final CommandResult result = set(simulation, player, Government.republic);

    expect(result.outcome, CommandOutcome.accepted);
    expect(nation.government, Government.republic);
    expect(nation.treasury, 500 - Governments.changeCost);
    expect(nation.stability, 70 - Governments.changeStabilityHit);
  });

  test('AFormTheCountryCannotPayForIsRefused', () {
    final Simulation simulation = newSimulation(32);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState nation = world.nations[player];
    nation.treasury = Governments.changeCost - 1;

    final CommandResult result = set(simulation, player, Government.dictatorship);

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(nation.government, Government.monarchy);
  });

  test('ADictatorshipCollectsMoreTaxThanAMonarchy', () {
    expect(Governments.taxMultiplier(Government.dictatorship),
        greaterThan(Governments.taxMultiplier(Government.monarchy)));
    expect(Governments.taxMultiplier(Government.monarchy),
        greaterThan(Governments.taxMultiplier(Government.theocracy)));
  });

  test('TheFormOfGovernmentSurvivesASave', () {
    final Simulation simulation = newSimulation(33);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    world.nations[player].treasury = 500;
    expect(set(simulation, player, Government.theocracy).outcome, CommandOutcome.accepted);

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(loaded.nations[player].government, Government.theocracy);
  });

  test('ARepublicGainsStabilityOnItsOwn', () {
    final Simulation simulation = newSimulation(34);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState nation = world.nations[player];
    nation.treasury = 500;
    nation.stability = 50;
    expect(set(simulation, player, Government.republic).outcome, CommandOutcome.accepted);
    final int afterChange = nation.stability;

    simulation.advanceTo(simulation.world.tick + 24, false); // one in-game day, one monthly check

    expect(nation.stability, greaterThanOrEqualTo(afterChange),
        reason: 'a republic should not lose stability by itself');
  });
}
