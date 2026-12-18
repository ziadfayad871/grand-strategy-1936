// M34 from the C# suite: debt is a ledger between two names. A loan moves money once
// and is repaid with interest, the instalment comes out of the treasury every month,
// a borrower who cannot pay falls into arrears and then defaults, and the Fund's
// programme stops when its condition is broken. Ported case for case from
// M34_DebtTests.cs, on the 2026 map the C# modern cases use.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/debt.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  Simulation modern(int seed) =>
      Simulation.createNew(map, seed, SimulationConfig(), map.findNationByTag('EGY'));

  test('ALoanMovesMoneyAndIsRecorded', () {
    final Simulation simulation = modern(401);
    final WorldState world = simulation.world;
    final int lender = world.playerNation;
    final int borrower = map.findNationByTag('JOR');
    final NationState a = world.nations[lender], b = world.nations[borrower];
    a.treasury = 500;
    b.treasury = 50;

    final CommandResult result = simulation.apply(SimCommand(CommandType.lendToNation, lender, world.tick,
        targetNation: borrower, amount: 200, textId: 60));
    expect(result.outcome, CommandOutcome.accepted);
    expect(a.treasury, 300);
    expect(b.treasury, 250);
    expect(world.loans.length, 1);
    expect(world.loans[0].outstanding, 200);
    expect(world.loans[0].ratePermille, 60);
  });

  test('InterestAccruesAndTheInstalmentIsPaid', () {
    final Simulation simulation = modern(402);
    final WorldState world = simulation.world;
    final int lender = world.playerNation;
    final int borrower = map.findNationByTag('JOR');
    final NationState b = world.nations[borrower];
    world.nations[lender].treasury = 500;
    b.treasury = 400;
    simulation.apply(SimCommand(CommandType.lendToNation, lender, world.tick,
        targetNation: borrower, amount: 200, textId: 60));

    final int before = world.loans[0].outstanding;
    final int treasuryBefore = b.treasury;
    DebtSystem.monthly(simulation);
    expect(world.loans.length, 1);
    expect(b.treasury, lessThan(treasuryBefore), reason: 'the instalment must leave the treasury');
    // the first month adds interest before the payment, so the balance falls by less
    // than the instalment
    expect(world.loans[0].outstanding, lessThan(before), reason: 'the balance must fall');
    expect(world.loans[0].outstanding, greaterThan(before - world.loans[0].monthlyPayment));
  });

  test('ABorrowerWithNoMoneyDefaultsAfterThreeMisses', () {
    final Simulation simulation = modern(403);
    final WorldState world = simulation.world;
    final int lender = world.playerNation;
    final int borrower = map.findNationByTag('JOR');
    final NationState b = world.nations[borrower];
    world.nations[lender].treasury = 500;
    b.treasury = 400;
    simulation.apply(SimCommand(CommandType.lendToNation, lender, world.tick,
        targetNation: borrower, amount: 200, textId: 60));
    b.treasury = 0;
    for (int i = 0; i < DebtSystem.defaultAfterMisses; i++) {
      DebtSystem.monthly(simulation);
    }
    expect(world.loans[0].defaulted, isTrue, reason: 'three misses is a default');
    expect(b.reputationScore(), lessThan(0.5), reason: 'a default costs reputation');
    expect(DebtSystem.offeredRate(world, borrower), DebtSystem.maxRatePermille);
  });

  test('TheFundLendsOnAConditionItActuallyChecks', () {
    final Simulation simulation = modern(404);
    final WorldState world = simulation.world;
    final int player = world.playerNation;
    final NationState me = world.nations[player];
    me.treasury = 10;
    me.taxRate = 40;

    final CommandResult loan = simulation
        .apply(SimCommand(CommandType.takeImfLoan, player, world.tick, amount: 200));
    expect(loan.outcome, CommandOutcome.accepted);
    expect(me.treasury, 210);
    expect(world.loans.length, 1);
    expect(DebtSystem.isImf(world.loans[0]), isTrue);

    // a second programme while the first is open is refused
    final CommandResult again = simulation
        .apply(SimCommand(CommandType.takeImfLoan, player, world.tick, amount: 100));
    expect(again.outcome, CommandOutcome.rejectedNotAllowed);

    // breaking the tax condition marks a missed payment on the programme
    me.taxRate = 30;
    DebtSystem.monthly(simulation);
    expect(world.loans[0].conditionBreaches, greaterThan(0),
        reason: 'the condition must be enforced');
  });

  test('LoansSurviveASaveAndReload', () {
    final Simulation simulation = modern(405);
    final WorldState world = simulation.world;
    final int lender = world.playerNation;
    final int borrower = map.findNationByTag('JOR');
    world.nations[lender].treasury = 500;
    simulation.apply(SimCommand(CommandType.lendToNation, lender, world.tick,
        targetNation: borrower, amount: 150, textId: 45));

    final Simulation loaded = Simulation.load(simulation.save(), map, SimulationConfig());
    expect(loaded.world.loans.length, 1);
    expect(loaded.world.loans[0].outstanding, 150);
    expect(loaded.world.loans[0].ratePermille, 45);
  });
}
