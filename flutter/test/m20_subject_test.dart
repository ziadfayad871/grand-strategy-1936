// M20 from the C# suite: a beaten nation can be made a vassal, it pays tribute out
// of its own income, it fights its overlord's war and cannot start its own, and the
// whole thing survives a save. Ported case for case from M20_SubjectTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/sim_systems/economy_system.dart';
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

  /// The biggest nation that is not the player, the way the C# fixture picks one.
  NationState other(Simulation simulation) {
    final WorldState world = simulation.world;
    NationState? biggest;
    int best = -1;
    for (int i = 1; i < world.nations.length; i++) {
      if (i == world.playerNation || world.nations[i].isDefeated) continue;
      final int size = world.provinces.where((ProvinceState p) => p.controller == i).length;
      if (size > best) {
        best = size;
        biggest = world.nations[i];
      }
    }
    if (biggest == null) throw StateError('no other nation');
    return biggest;
  }

  void declareWarOn(Simulation simulation, NationState actor, NationState target) {
    simulation.apply(
        SimCommand(CommandType.declareWar, actor.id, simulation.world.tick, targetNation: target.id));
  }

  test('AWonWarCanBeEndedByMakingTheEnemyAVassal', () {
    final Simulation simulation = newSimulation(51);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final NationState enemy = other(simulation);
    player.treasury = 500;
    declareWarOn(simulation, player, enemy);

    final CommandResult result = simulation.apply(SimCommand(CommandType.demandSubmission, player.id,
        simulation.world.tick, targetNation: enemy.id, amount: SubjectKind.vassal));

    expect(result.outcome, CommandOutcome.accepted);
    expect(enemy.subject, SubjectKind.vassal);
    expect(enemy.overlord, player.id);
    expect(player.isAtWarWith(enemy.id), isFalse);
    expect(player.treasury, 500 - Subjects.demandCost);
  });

  test('ANationTwiceYourSizeIsNotMadeToSubmitInPeace', () {
    final Simulation simulation = newSimulation(52);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final NationState enemy = other(simulation);
    player.treasury = 500;
    final int mine = simulation.world.provinces.where((ProvinceState p) => p.controller == player.id).length;
    final int theirs = simulation.world.provinces.where((ProvinceState p) => p.controller == enemy.id).length;
    expect(mine, lessThan(theirs * 2),
        reason: 'the fixture expects the other nation to be big enough to refuse');

    final CommandResult result = simulation.apply(SimCommand(CommandType.demandSubmission, player.id,
        simulation.world.tick, targetNation: enemy.id, amount: SubjectKind.vassal));

    expect(result.outcome, CommandOutcome.rejectedNotAllowed);
    expect(enemy.subject, SubjectKind.independent);
  });

  test('WithoutTheEnvoysMoneyNothingIsDemanded', () {
    final Simulation simulation = newSimulation(53);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final NationState enemy = other(simulation);
    player.treasury = 0;
    declareWarOn(simulation, player, enemy);

    final CommandResult result = simulation.apply(SimCommand(CommandType.demandSubmission, player.id,
        simulation.world.tick, targetNation: enemy.id, amount: SubjectKind.protectorate));

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(enemy.subject, SubjectKind.independent);
  });

  test('AVassalPaysPartOfItsIncomeToTheOverlord', () {
    final Simulation plain = newSimulation(54);
    final Simulation taxed = newSimulation(54);
    final NationState subjectPlain = other(plain);
    final NationState subjectTaxed = taxed.world.nations[subjectPlain.id];
    final NationState overlordPlain = plain.world.nations[plain.world.playerNation];
    final NationState overlordTaxed = taxed.world.nations[taxed.world.playerNation];
    subjectTaxed.subject = SubjectKind.vassal;
    subjectTaxed.overlord = overlordTaxed.id;

    final int subjectBefore = subjectPlain.treasury;
    final int overlordBefore = overlordPlain.treasury;
    EconomySystem.monthly(plain);
    EconomySystem.monthly(taxed);

    final int plainSubjectDelta = subjectPlain.treasury - subjectBefore;
    final int taxedSubjectDelta = subjectTaxed.treasury - subjectBefore;
    final int paid = plainSubjectDelta - taxedSubjectDelta;
    final int plainOverlordDelta = overlordPlain.treasury - overlordBefore;
    final int taxedOverlordDelta = overlordTaxed.treasury - overlordBefore;
    expect(paid, greaterThan(0), reason: 'the vassal hands over a share of what it collects');
    expect(subjectTaxed.treasury, greaterThanOrEqualTo(0));
    expect(taxedOverlordDelta, greaterThanOrEqualTo(plainOverlordDelta),
        reason: 'the overlord collects at least what it would have without the tribute');
  });

  test('AVassalFightsItsOverlordsWarAndCannotStartItsOwn', () {
    final Simulation simulation = newSimulation(55);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    final NationState vassal = other(simulation);
    NationState? third;
    for (int i = 1; i < world.nations.length; i++) {
      if (i != player.id && i != vassal.id && !world.nations[i].isDefeated) {
        third = world.nations[i];
        break;
      }
    }
    player.treasury = 1000;
    declareWarOn(simulation, player, vassal);
    simulation.apply(SimCommand(CommandType.demandSubmission, player.id, world.tick,
        targetNation: vassal.id, amount: SubjectKind.vassal));

    final CommandResult ownWar =
        simulation.apply(SimCommand(CommandType.declareWar, vassal.id, world.tick, targetNation: third!.id));
    expect(ownWar.outcome, CommandOutcome.rejectedNotAllowed);

    declareWarOn(simulation, player, third);
    expect(vassal.isAtWarWith(third.id), isTrue,
        reason: 'the vassal is dragged into its overlord war');
  });

  test('TheSubjectRelationSurvivesASave', () {
    final Simulation simulation = newSimulation(56);
    final NationState player = simulation.world.nations[simulation.world.playerNation];
    final NationState enemy = other(simulation);
    player.treasury = 500;
    declareWarOn(simulation, player, enemy);
    simulation.apply(SimCommand(CommandType.demandSubmission, player.id, simulation.world.tick,
        targetNation: enemy.id, amount: SubjectKind.protectorate));

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), map);
    final NationState restored = loaded.nations[enemy.id];
    expect(restored.subject, SubjectKind.protectorate);
    expect(restored.overlord, player.id);
  });
}
