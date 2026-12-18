// M38 from the C# suite: an embassy costs money, buys goodwill now, and keeps
// buying a point a month while it stands; a third country carries a message only
// when we have an embassy there. Ported case for case from M38_EmbassyTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/diplomacy_system.dart';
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

  test('OpeningAnEmbassyCostsTreasuryAndBuysGoodwill', () {
    final Simulation simulation = newSimulation(71);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    final int before = world.relation(player.id, 2);

    final CommandResult result = simulation
        .apply(SimCommand(CommandType.openEmbassy, player.id, world.tick, targetNation: 2));

    expect(result.outcome, CommandOutcome.accepted);
    expect(player.treasury, 500 - DiplomacySystem.embassyCost);
    expect(world.relation(player.id, 2), before + DiplomacySystem.embassyOpeningGain);
    expect(DiplomacySystem.find(world, player.id, 2), isNotNull);
  });

  test('AnEmbassyMovesTheRelationshipEveryMonth', () {
    final Simulation simulation = newSimulation(72);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    simulation.apply(SimCommand(CommandType.openEmbassy, player.id, world.tick, targetNation: 2));
    final int afterOpening = world.relation(player.id, 2);

    DiplomacySystem.monthlyDrift(simulation);

    expect(world.relation(player.id, 2), afterOpening + DiplomacySystem.embassyMonthlyDrift);
  });

  test('AnEmbassyStopsAtTheCeiling', () {
    final Simulation simulation = newSimulation(73);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    simulation.apply(SimCommand(CommandType.openEmbassy, player.id, world.tick, targetNation: 2));
    world.setRelation(player.id, 2, DiplomacySystem.embassyCeiling);

    DiplomacySystem.monthlyDrift(simulation);

    expect(world.relation(player.id, 2), DiplomacySystem.embassyCeiling);
  });

  test('ANationAtWarWillNotTakeAnEmbassy', () {
    final Simulation simulation = newSimulation(74);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    player.atWarWith.add(2);

    final CommandResult result = simulation
        .apply(SimCommand(CommandType.openEmbassy, player.id, world.tick, targetNation: 2));

    expect(result.outcome, isNot(CommandOutcome.accepted));
    expect(player.treasury, 500);
    expect(DiplomacySystem.find(world, player.id, 2), isNull);
  });

  test('MediationNeedsAnEmbassyInTheGoBetween', () {
    final Simulation simulation = newSimulation(75);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    world.setRelation(3, 2, 30);
    final int before = world.relation(player.id, 2);

    final CommandResult refused = simulation
        .apply(SimCommand(CommandType.mediate, player.id, world.tick, targetNation: 2, amount: 3));
    expect(refused.outcome, isNot(CommandOutcome.accepted));
    expect(world.relation(player.id, 2), before);

    simulation.apply(SimCommand(CommandType.openEmbassy, player.id, world.tick, targetNation: 3));
    final CommandResult accepted = simulation
        .apply(SimCommand(CommandType.mediate, player.id, world.tick, targetNation: 2, amount: 3));
    expect(accepted.outcome, CommandOutcome.accepted);
    expect(world.relation(player.id, 2), before + DiplomacySystem.mediationGain);
  });

  test('EmbassiesComeBackFromASave', () {
    final Simulation simulation = newSimulation(76);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.treasury = 500;
    simulation.apply(SimCommand(CommandType.openEmbassy, player.id, world.tick, targetNation: 2));

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(DiplomacySystem.find(loaded, player.id, 2), isNotNull);
    expect(loaded.embassies.length, 1);
  });
}
