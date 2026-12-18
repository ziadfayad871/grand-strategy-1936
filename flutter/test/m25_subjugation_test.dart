// M25 from the C# suite: a machine nation asks a beaten enemy to submit, a person
// gets asked rather than told, and a competent foreign minister cools the grudges
// its country carries. Ported case for case from M25_SubjugationTests.cs.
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

  int controlledBy(WorldState world, int nation) =>
      world.provinces.where((ProvinceState p) => p.controller == nation).length;

  /// Hands [nation] ground until it is the larger side by the ratio the rule wants.
  void grow(WorldState world, int nation, int target) {
    int give = 0;
    for (int i = 0; i < world.provinces.length && give < target; i++) {
      if (world.provinces[i].controller == nation) continue;
      world.provinces[i].controller = nation;
      give++;
    }
  }

  test('ADemandNeedsAWarAndABeatEnemy', () {
    final Simulation simulation = newSimulation(101);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState otherNation = other(simulation, player.id);
    player.treasury = 500;
    otherNation.treasury = 500;

    expect(Subjugation.wouldDemand(world, otherNation, player), isFalse, reason: 'no war, no demand');

    simulation
        .apply(SimCommand(CommandType.declareWar, player.id, world.tick, targetNation: otherNation.id));
    player.warExhaustion = 90; // the one being asked must be worn down
    final int mine = controlledBy(world, player.id);
    final int theirs = controlledBy(world, otherNation.id);
    final bool ratio = theirs * 100 >= mine * Subjugation.provinceRatioPercent;
    expect(Subjugation.wouldDemand(world, otherNation, player), ratio);
  });

  test('AMachineNationDemandsAndTheOtherMachineSubmits', () {
    final Simulation simulation = newSimulation(102);
    final WorldState world = simulation.world;
    final NationState a = other(simulation, world.playerNation);
    final NationState b = other(simulation, a.id);
    expect(a.id, isNot(b.id));
    a.treasury = 500;
    b.warExhaustion = 90;
    simulation.apply(SimCommand(CommandType.declareWar, a.id, world.tick, targetNation: b.id));
    // make a much the larger of the two, the way a won war leaves it
    grow(world, a.id, controlledBy(world, b.id) * Subjugation.provinceRatioPercent ~/ 100);
    expect(Subjugation.wouldDemand(world, a, b), isTrue);

    simulation.apply(SimCommand(CommandType.demandSubmission, a.id, world.tick,
        targetNation: b.id, amount: SubjectKind.vassal));

    expect(b.subject, SubjectKind.vassal);
    expect(b.overlord, a.id);
  });

  test('APersonIsAskedRatherThanTold', () {
    final Simulation simulation = newSimulation(103);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState ai = other(simulation, player.id);
    ai.treasury = 500;
    player.warExhaustion = 90;
    simulation.apply(SimCommand(CommandType.declareWar, ai.id, world.tick, targetNation: player.id));
    grow(world, ai.id, controlledBy(world, player.id) * Subjugation.provinceRatioPercent ~/ 100);

    Subjugation.monthly(simulation);

    expect(player.pendingDemandFrom, ai.id);
    expect(player.subject, SubjectKind.independent);
    expect(world.events.ofType(EventType.submissionDemanded), isNotEmpty);
  });

  test('SubmittingKeepsTheCountryAndRefusingKeepsTheWar', () {
    final Simulation simulation = newSimulation(104);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState ai = other(simulation, player.id);
    simulation.apply(SimCommand(CommandType.declareWar, ai.id, world.tick, targetNation: player.id));

    player.pendingDemandFrom = ai.id;
    final CommandResult accepted =
        simulation.apply(SimCommand(CommandType.acceptSubmission, player.id, world.tick));
    expect(accepted.outcome, CommandOutcome.accepted);
    expect(player.subject, SubjectKind.vassal);
    expect(player.overlord, ai.id);
    expect(player.isAtWarWith(ai.id), isFalse);
    expect(player.pendingDemandFrom, Subjects.noOverlord);

    // a second demand, refused this time
    player.subject = SubjectKind.independent;
    player.overlord = Subjects.noOverlord;
    player.pendingDemandFrom = ai.id;
    final int before = ai.grievances[player.id];
    final CommandResult refused =
        simulation.apply(SimCommand(CommandType.refuseSubmission, player.id, world.tick));
    expect(refused.outcome, CommandOutcome.accepted);
    expect(player.subject, SubjectKind.independent);
    expect(ai.grievances[player.id], greaterThan(before));
  });

  test('WithNoDemandWaitingThereIsNothingToAnswer', () {
    final Simulation simulation = newSimulation(105);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    expect(
        simulation
            .apply(SimCommand(CommandType.acceptSubmission, player.id, simulation.world.tick))
            .outcome,
        CommandOutcome.rejectedInvalidTarget);
    expect(player.subject, SubjectKind.independent);
  });

  test('ACompetentForeignMinisterCoolsGrudges', () {
    final Simulation simulation = newSimulation(106);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.ministers[3] = Minister(90, 50);
    for (int g = 0; g < player.grievances.length; g++) {
      player.grievances[g] = 40;
    }

    Subjugation.decayGrievances(world);

    expect(player.grievances[1], 38);

    final NationState weak = other(simulation, player.id);
    weak.ministers[3] = Minister(20, 50);
    for (int g = 0; g < weak.grievances.length; g++) {
      weak.grievances[g] = 40;
    }
    Subjugation.decayGrievances(world);
    expect(weak.grievances[player.id], 40);
  });

  test('APendingDemandSurvivesASave', () {
    final Simulation simulation = newSimulation(107);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.pendingDemandFrom = other(simulation, player.id).id;

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), map);

    expect(loaded.nations[player.id].pendingDemandFrom, player.pendingDemandFrom);
  });
}
