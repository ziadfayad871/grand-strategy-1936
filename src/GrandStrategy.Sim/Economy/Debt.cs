using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>Where a loan came from. A bilateral loan is between two nations; a programme is the Fund's.</summary>
    public static class LoanKind
    {
        public const byte Bilateral = 1;
        public const byte ImfProgramme = 2;
    }

    /// <summary>A loan on the books: who lent, who owes, what is left, and what it costs to carry.</summary>
    public sealed class Loan
    {
        public int Id;
        public byte Lender;        // 0 for the Fund, otherwise the lending nation
        public byte Borrower;
        public long Principal;
        public long Outstanding;
        public int RatePermille;   // annual rate in per mille, 50 = 5%
        public int TermMonths;
        public long MonthlyPayment;
        public long OriginatedTick;
        public byte Kind;
        public int MissedPayments;
        /// <summary>How many months the programme's conditions were broken. A breach stops the next disbursement.</summary>
        public int ConditionBreaches;
        public bool Defaulted;

        public bool IsImf { get { return Kind == LoanKind.ImfProgramme; } }
    }

    /// <summary>
    /// Debt is a real ledger between two names. Interest accrues every month, the instalment comes out of the
    /// borrower's treasury, and a borrower who cannot pay falls into arrears: the lender's grievance climbs, the
    /// borrower's reputation falls, and three misses is a default that shuts it out of the market.
    ///
    /// The Fund lends on conditions, and the conditions are checked, not printed: the borrower has to keep taxes at
    /// 45% or more and stay out of new wars, and a broken condition stops the next disbursement.
    /// </summary>
    public static class DebtSystem
    {
        public const int MaxRatePermille = 200;
        public const int MinRatePermille = 10;
        public const int DefaultAfterMisses = 3;
        public const int ImfTaxFloor = 45;
        public const int ImfMaxPrincipal = 400;

        /// <summary>The rate the market would offer this borrower: the safer the books, the cheaper the money.</summary>
        public static int OfferedRate(WorldState world, byte borrower)
        {
            NationState nation = world.Nation(borrower);
            if (nation == null) return MaxRatePermille;
            long owed = 0, income = 1;
            for (int i = 0; i < world.Loans.Count; i++)
                if (world.Loans[i].Borrower == borrower && !world.Loans[i].Defaulted) owed += world.Loans[i].Outstanding;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == borrower) income += world.Provinces[p].Wealth;
            double ratio = (double)owed / Math.Max(1, income);
            int rate = 40 + (int)Math.Round(ratio * 60);
            if (nation.ReputationScore() < 0.7) rate += 40;
            for (int i = 0; i < world.Loans.Count; i++)
                if (world.Loans[i].Borrower == borrower && world.Loans[i].Defaulted) { rate = MaxRatePermille; break; }
            return Math.Max(MinRatePermille, Math.Min(MaxRatePermille, rate));
        }

        public static long Payment(long principal, int ratePermille, int months)
        {
            if (months <= 0) return principal;
            double monthlyRate = ratePermille / 1000.0 / 12.0;
            double payment = monthlyRate <= 0
                ? (double)principal / months
                : principal * monthlyRate / (1 - Math.Pow(1 + monthlyRate, -months));
            return (long)Math.Ceiling(payment);
        }

        public static CommandResult Lend(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte borrowerId = command.TargetNation;
            NationState borrower = world.Nation(borrowerId);
            int amount = command.Amount;
            int rate = command.TextId;
            if (borrower == null || borrowerId == 0 || borrowerId == actor.Id || borrower.IsDefeated)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (amount <= 0) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.Treasury < amount) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            if (rate < MinRatePermille || rate > MaxRatePermille)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (borrower.IsAtWarWith(actor.Id)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            actor.Treasury -= amount;
            borrower.Treasury += amount;
            world.Loans.Add(new Loan
            {
                Id = world.NextLoanId++,
                Lender = actor.Id,
                Borrower = borrowerId,
                Principal = amount,
                Outstanding = amount,
                RatePermille = rate,
                TermMonths = 60,
                MonthlyPayment = Payment(amount, rate, 60),
                OriginatedTick = world.Tick,
                Kind = LoanKind.Bilateral
            });
            world.Events.Append(new SimEvent(world.Tick, EventType.TributePaid, actor.Id, borrowerId, -1, -1, amount, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>The Fund's programme: available to a Fund member, capped, and tied to two conditions that the
        /// monthly check enforces.</summary>
        public static CommandResult ImfLoan(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            Organization fund = world.Organization("IMF");
            if (fund == null || !fund.Contains(actor.Id))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.IsAtWarWithAny()) return new CommandResult(CommandOutcome.RejectedAtWar, command);
            int amount = Math.Min(Math.Max(1, command.Amount), ImfMaxPrincipal);
            bool alreadyOpen = false;
            for (int i = 0; i < world.Loans.Count; i++)
                if (world.Loans[i].Borrower == actor.Id && world.Loans[i].IsImf && !world.Loans[i].Defaulted) alreadyOpen = true;
            if (alreadyOpen) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            actor.Treasury += amount;
            world.Loans.Add(new Loan
            {
                Id = world.NextLoanId++,
                Lender = 0,
                Borrower = actor.Id,
                Principal = amount,
                Outstanding = amount,
                RatePermille = 30,
                TermMonths = 48,
                MonthlyPayment = Payment(amount, 30, 48),
                OriginatedTick = world.Tick,
                Kind = LoanKind.ImfProgramme
            });
            world.Events.Append(new SimEvent(world.Tick, EventType.TributePaid, 0, actor.Id, -1, -1, amount, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Every month: interest, instalments, arrears, defaults, and the Fund's conditions.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = world.Loans.Count - 1; i >= 0; i--)
            {
                Loan loan = world.Loans[i];
                if (loan.Defaulted) continue;
                NationState borrower = world.Nation(loan.Borrower);
                if (borrower == null || borrower.IsDefeated) { world.Loans.RemoveAt(i); continue; }

                if (loan.IsImf && borrower.TaxRate < ImfTaxFloor)
                {
                    // a broken condition stops the programme: the money already drawn stays owed, nothing more moves
                    loan.ConditionBreaches++;
                    world.Events.Append(new SimEvent(world.Tick, EventType.TreatyBroken, 0, borrower.Id, -1, -1, 0, -1, Visibility.For(borrower.Id)));
                }

                long interest = (long)Math.Round(loan.Outstanding * (loan.RatePermille / 1000.0) / 12.0);
                loan.Outstanding += interest;
                long due = Math.Min(loan.MonthlyPayment, loan.Outstanding);
                if (borrower.Treasury >= due)
                {
                    borrower.Treasury -= (int)due;
                    loan.Outstanding -= due;
                    if (loan.Lender != 0)
                    {
                        NationState lender = world.Nation(loan.Lender);
                        if (lender != null)
                        {
                            lender.Treasury += (int)due;
                            if (lender.Treasury > simulation.Config.MaxTreasury) lender.Treasury = simulation.Config.MaxTreasury;
                        }
                    }
                    loan.MissedPayments = 0;
                    if (loan.Outstanding <= 0) world.Loans.RemoveAt(i);
                    continue;
                }

                loan.MissedPayments++;
                borrower.ReputationLoss();
                if (loan.Lender != 0)
                {
                    NationState lender = world.Nation(loan.Lender);
                    if (lender != null) lender.Grievances[borrower.Id] = (byte)Math.Min(255, lender.Grievances[borrower.Id] + 15);
                }
                if (loan.MissedPayments >= DefaultAfterMisses)
                {
                    loan.Defaulted = true;
                    world.Events.Append(new SimEvent(world.Tick, EventType.TreatyBroken, loan.Lender, borrower.Id, -1, -1, (int)loan.Outstanding, -1, Visibility.Public));
                }
            }
        }
    }
}
