// M27 from the C# suite: a demand on a person has a deadline. Silence is a
// refusal, and the war carries on. Ported case for case from
// M27_DemandDeadlineTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/subjugation.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/subject.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  NationState other(Simulation simulation, int skip) {
    for (int i = 1; i < simulation.world.nations.length; i++) {
      if (i != skip && !simulation.world.nations[i].isDefeated) return simulation.world.nations[i];
    }
    throw StateError('no other nation');
  }

  test('ADemandIsGivenAMonthToAnswer', () {
    final Simulation simulation = newSimulation(121);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState ai = other(simulation, player.id);
    ai.treasury = 500;
    player.warExhaustion = 90;
    simulation.apply(SimCommand(CommandType.declareWar, ai.id, world.tick, targetNation: player.id));
    final int needed = world.countControlledBy(player.id) * Subjugation.provinceRatioPercent ~/ 100;
    int give = 0;
    for (int i = 0; i < world.provinces.length && give < needed; i++) {
      if (world.provinces[i].controller == player.id) continue;
      world.provinces[i].controller = ai.id;
      give++;
    }

    Subjugation.monthly(simulation);

    expect(player.pendingDemandFrom, ai.id);
    expect(player.demandExpiresTick, world.tick + Subjugation.demandWindowTicks);
  });

  test('BeforeTheDeadlineTheDemandStillStands', () {
    final Simulation simulation = newSimulation(122);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState ai = other(simulation, player.id);
    player.pendingDemandFrom = ai.id;
    player.demandExpiresTick = world.tick + 100;

    Subjugation.expireDemands(simulation);

    expect(player.pendingDemandFrom, ai.id);
  });

  test('SilenceIsARefusalAndTheWarCarriesOn', () {
    final Simulation simulation = newSimulation(123);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState ai = other(simulation, player.id);
    simulation.apply(SimCommand(CommandType.declareWar, ai.id, world.tick, targetNation: player.id));
    player.pendingDemandFrom = ai.id;
    player.demandExpiresTick = world.tick + 10;
    final int before = ai.grievances[player.id];

    Subjugation.expireDemands(simulation);
    world.tick += 20;
    Subjugation.expireDemands(simulation);

    expect(player.pendingDemandFrom, Subjects.noOverlord);
    expect(player.demandExpiresTick, 0);
    expect(player.subject, SubjectKind.independent);
    expect(player.isAtWarWith(ai.id), isTrue, reason: 'an unanswered demand does not end the war');
    expect(ai.grievances[player.id], greaterThan(before), reason: 'silence is remembered');
    bool logged = false;
    for (int i = 0; i < world.events.count; i++) {
      if (world.events[i].type == EventType.submissionExpired) logged = true;
    }
    expect(logged, isTrue, reason: 'the lapse is in the log');
  });

  test('AnsweringInTimeClearsTheDeadline', () {
    final Simulation simulation = newSimulation(124);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState ai = other(simulation, player.id);
    simulation.apply(SimCommand(CommandType.declareWar, ai.id, world.tick, targetNation: player.id));
    player.pendingDemandFrom = ai.id;
    player.demandExpiresTick = world.tick + 100;

    expect(simulation.apply(SimCommand(CommandType.refuseSubmission, player.id, world.tick)).outcome,
        CommandOutcome.accepted);

    expect(player.demandExpiresTick, 0);
    expect(player.pendingDemandFrom, Subjects.noOverlord);
  });

  test('TheDeadlineSurvivesASave', () {
    final Simulation simulation = newSimulation(125);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.pendingDemandFrom = other(simulation, player.id).id;
    player.demandExpiresTick = world.tick + 500;

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);

    expect(loaded.nations[player.id].demandExpiresTick, player.demandExpiresTick);
  });
}
