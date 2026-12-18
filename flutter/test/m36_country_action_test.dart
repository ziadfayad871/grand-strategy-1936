// M36 from the C# suite: the two country-level moves the country card offers.
// Courting a nation costs money and buys goodwill; propaganda costs money, costs
// the target stability and costs us the relation. Ported case for case from
// M36_CountryActionTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/diplomacy_system.dart';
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

  test('CourtingANationSpendsTreasuryAndRaisesTheRelation', () {
    final Simulation simulation = newSimulation(51);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    final int before = world.relation(player.id, 2);

    final CommandResult result = simulation
        .apply(SimCommand(CommandType.improveRelations, player.id, world.tick, targetNation: 2));

    expect(result.outcome, CommandOutcome.accepted);
    expect(player.treasury, 500 - DiplomacySystem.improveRelationsCost);
    expect(world.relation(player.id, 2), before + DiplomacySystem.improveRelationsGain);
  });

  test('CourtingWithoutTheMoneyIsRefusedAndChangesNothing', () {
    final Simulation simulation = newSimulation(52);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = DiplomacySystem.improveRelationsCost - 1;
    final int before = world.relation(player.id, 2);

    final CommandResult result = simulation
        .apply(SimCommand(CommandType.improveRelations, player.id, world.tick, targetNation: 2));

    expect(result.outcome, isNot(CommandOutcome.accepted));
    expect(player.treasury, DiplomacySystem.improveRelationsCost - 1);
    expect(world.relation(player.id, 2), before);
  });

  test('PropagandaLowersTheirStabilityAndOurRelation', () {
    final Simulation simulation = newSimulation(53);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState target = world.nations[2];
    player.treasury = 500;
    target.stability = 60;
    world.setRelation(player.id, target.id, 20);

    final CommandResult result = simulation
        .apply(SimCommand(CommandType.propaganda, player.id, world.tick, targetNation: target.id));

    expect(result.outcome, CommandOutcome.accepted);
    expect(player.treasury, 500 - DiplomacySystem.propagandaCost);
    expect(target.stability, 60 - DiplomacySystem.propagandaStabilityLoss);
    expect(world.relation(player.id, target.id), 20 - DiplomacySystem.propagandaRelationLoss);
  });

  test('PropagandaIsRefusedAgainstANationWeAreAtWarWith', () {
    final Simulation simulation = newSimulation(54);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState target = world.nations[2];
    player.treasury = 500;
    player.atWarWith.add(target.id);
    target.stability = 60;

    final CommandResult result = simulation
        .apply(SimCommand(CommandType.propaganda, player.id, world.tick, targetNation: target.id));

    expect(result.outcome, isNot(CommandOutcome.accepted));
    expect(player.treasury, 500);
    expect(target.stability, 60);
  });
}
