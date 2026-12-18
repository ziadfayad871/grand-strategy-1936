// Port of src/GrandStrategy.Sim/Economy/Debt.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class LoanKind {
  static const int bilateral = 1;
  static const int imfProgramme = 2;
}

class DebtSystem {
  static const int maxRatePermille = 200;
  static const int minRatePermille = 10;
  static const int defaultAfterMisses = 3;
  static const int imfTaxFloor = 45;
  static const int imfMaxPrincipal = 400;

  static bool isImf(Loan loan) => loan.kind == LoanKind.imfProgramme;

  static int offeredRate(WorldState world, int borrower) {
    final NationState? nation = world.nation(borrower);
    if (nation == null) return maxRatePermille;
    int owed = 0, income = 1;
    for (int i = 0; i < world.loans.length; i++) {
      if (world.loans[i].borrower == borrower && !world.loans[i].defaulted) {
        owed += world.loans[i].outstanding;
      }
    }
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].controller == borrower) income += world.provinces[p].wealth;
    }
    final double ratio = owed / math.max(1, income);
    int rate = 40 + _roundHalfEven(ratio * 60);
    if (nation.reputationScore() < 0.7) rate += 40;
    for (int i = 0; i < world.loans.length; i++) {
      if (world.loans[i].borrower == borrower && world.loans[i].defaulted) {
        rate = maxRatePermille;
        break;
      }
    }
    return math.max(minRatePermille, math.min(maxRatePermille, rate));
  }

  static int payment(int principal, int ratePermille, int months) {
    if (months <= 0) return principal;
    final double monthlyRate = ratePermille / 1000.0 / 12.0;
    final double pay = monthlyRate <= 0
        ? principal / months
        : principal * monthlyRate / (1 - math.pow(1 + monthlyRate, -months));
    return pay.ceil();
  }

  static CommandResult lend(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int borrowerId = command.targetNation;
    final NationState? borrower = world.nation(borrowerId);
    final int amount = command.amount;
    final int rate = command.textId;
    if (borrower == null || borrowerId == 0 || borrowerId == actor.id || borrower.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (amount <= 0) return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    if (actor.treasury < amount) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    if (rate < minRatePermille || rate > maxRatePermille) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (borrower.isAtWarWith(actor.id)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }

    actor.treasury -= amount;
    borrower.treasury += amount;
    world.loans.add(Loan()
      ..id = world.nextLoanId++
      ..lender = actor.id
      ..borrower = borrowerId
      ..principal = amount
      ..outstanding = amount
      ..ratePermille = rate
      ..termMonths = 60
      ..monthlyPayment = payment(amount, rate, 60)
      ..originatedTick = world.tick
      ..kind = LoanKind.bilateral);
    world.events.append(SimEvent(world.tick, EventType.tributePaid, actor.id, borrowerId, -1, -1,
        amount, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult imfLoan(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final Organization? fund = world.organization('IMF');
    if (fund == null || !fund.contains(actor.id)) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (actor.isAtWarWithAny()) {
      return CommandResult(CommandOutcome.rejectedAtWar, command);
    }
    final int amount = math.min(math.max(1, command.amount), imfMaxPrincipal);
    bool alreadyOpen = false;
    for (int i = 0; i < world.loans.length; i++) {
      if (world.loans[i].borrower == actor.id &&
          isImf(world.loans[i]) &&
          !world.loans[i].defaulted) {
        alreadyOpen = true;
      }
    }
    if (alreadyOpen) return CommandResult(CommandOutcome.rejectedNotAllowed, command);

    actor.treasury += amount;
    world.loans.add(Loan()
      ..id = world.nextLoanId++
      ..lender = 0
      ..borrower = actor.id
      ..principal = amount
      ..outstanding = amount
      ..ratePermille = 30
      ..termMonths = 48
      ..monthlyPayment = payment(amount, 30, 48)
      ..originatedTick = world.tick
      ..kind = LoanKind.imfProgramme);
    world.events.append(SimEvent(world.tick, EventType.tributePaid, 0, actor.id, -1, -1, amount, -1,
        Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = world.loans.length - 1; i >= 0; i--) {
      final Loan loan = world.loans[i];
      if (loan.defaulted) continue;
      final NationState? borrower = world.nation(loan.borrower);
      if (borrower == null || borrower.isDefeated) {
        world.loans.removeAt(i);
        continue;
      }

      if (isImf(loan) && borrower.taxRate < imfTaxFloor) {
        loan.conditionBreaches++;
        world.events.append(SimEvent(world.tick, EventType.treatyBroken, 0, borrower.id, -1, -1, 0, -1,
            Visibility.forNation(borrower.id)));
      }

      final int interest =
          _roundHalfEven(loan.outstanding * (loan.ratePermille / 1000.0) / 12.0);
      loan.outstanding += interest;
      final int due = math.min(loan.monthlyPayment, loan.outstanding);
      if (borrower.treasury >= due) {
        borrower.treasury -= due;
        loan.outstanding -= due;
        if (loan.lender != 0) {
          final NationState? lender = world.nation(loan.lender);
          if (lender != null) {
            lender.treasury += due;
            if (lender.treasury > simulation.config.maxTreasury) {
              lender.treasury = simulation.config.maxTreasury;
            }
          }
        }
        loan.missedPayments = 0;
        if (loan.outstanding <= 0) world.loans.removeAt(i);
        continue;
      }

      loan.missedPayments++;
      borrower.reputationLoss();
      if (loan.lender != 0) {
        final NationState? lender = world.nation(loan.lender);
        if (lender != null) {
          lender.grievances[borrower.id] = math.min(255, lender.grievances[borrower.id] + 15);
        }
      }
      if (loan.missedPayments >= defaultAfterMisses) {
        loan.defaulted = true;
        world.events.append(SimEvent(world.tick, EventType.treatyBroken, loan.lender, borrower.id,
            -1, -1, loan.outstanding, -1, Visibility.publicAll));
      }
    }
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
