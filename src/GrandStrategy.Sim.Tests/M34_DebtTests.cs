using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M34: debt is a ledger between two names. A loan moves money once and is repaid with interest, the
    /// instalment comes out of the treasury every month, a borrower who cannot pay falls into arrears and then
    /// defaults, and the Fund's programme stops when its condition is broken.</summary>
    public class M34_DebtTests
    {
        private static Simulation Modern(ulong seed)
        {
            ProvinceMap map = ProvinceMap.Load(RepoPaths.ModernMapFile);
            return Simulation.CreateNew(map, seed, new SimulationConfig(), SimFixture.NationByTag(map, "EGY"));
        }

        [Fact]
        public void ALoanMovesMoneyAndIsRecorded()
        {
            Simulation simulation = Modern(401);
            WorldState world = simulation.World;
            byte lender = world.PlayerNation;
            byte borrower = (byte)SimFixture.NationByTag(simulation.Map, "JOR");
            NationState a = world.Nation(lender), b = world.Nation(borrower);
            a.Treasury = 500; b.Treasury = 50;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.LendToNation, lender, world.Tick, borrower, -1, 0, 200, 60));
            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(300, a.Treasury);
            Assert.Equal(250, b.Treasury);
            Assert.Single(world.Loans);
            Assert.Equal(200, world.Loans[0].Outstanding);
            Assert.Equal(60, world.Loans[0].RatePermille);
        }

        [Fact]
        public void InterestAccruesAndTheInstalmentIsPaid()
        {
            Simulation simulation = Modern(402);
            WorldState world = simulation.World;
            byte lender = world.PlayerNation;
            byte borrower = (byte)SimFixture.NationByTag(simulation.Map, "JOR");
            NationState b = world.Nation(borrower);
            world.Nation(lender).Treasury = 500;
            b.Treasury = 400;
            simulation.Apply(new SimCommand(CommandType.LendToNation, lender, world.Tick, borrower, -1, 0, 200, 60));

            long before = world.Loans[0].Outstanding;
            int treasuryBefore = b.Treasury;
            DebtSystem.Monthly(simulation);
            Assert.True(world.Loans.Count == 1);
            Assert.True(b.Treasury < treasuryBefore, "the instalment must leave the treasury");
            // the first month adds interest before the payment, so the balance falls by less than the instalment
            Assert.True(world.Loans[0].Outstanding < before, "the balance must fall");
            Assert.True(world.Loans[0].Outstanding > before - world.Loans[0].MonthlyPayment);
        }

        [Fact]
        public void ABorrowerWithNoMoneyDefaultsAfterThreeMisses()
        {
            Simulation simulation = Modern(403);
            WorldState world = simulation.World;
            byte lender = world.PlayerNation;
            byte borrower = (byte)SimFixture.NationByTag(simulation.Map, "JOR");
            NationState b = world.Nation(borrower);
            world.Nation(lender).Treasury = 500;
            b.Treasury = 400;
            simulation.Apply(new SimCommand(CommandType.LendToNation, lender, world.Tick, borrower, -1, 0, 200, 60));
            b.Treasury = 0;
            for (int i = 0; i < DebtSystem.DefaultAfterMisses; i++) DebtSystem.Monthly(simulation);
            Assert.True(world.Loans[0].Defaulted, "three misses is a default");
            Assert.True(b.ReputationScore() < 0.5, "a default costs reputation");
            Assert.Equal(DebtSystem.MaxRatePermille, DebtSystem.OfferedRate(world, borrower));
        }

        [Fact]
        public void TheFundLendsOnAConditionItActuallyChecks()
        {
            Simulation simulation = Modern(404);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState me = world.Nation(player);
            me.Treasury = 10;
            me.TaxRate = 40;

            CommandResult loan = simulation.Apply(new SimCommand(CommandType.TakeImfLoan, player, world.Tick, 0, -1, 0, 200, 0));
            Assert.Equal(CommandOutcome.Accepted, loan.Outcome);
            Assert.Equal(210, me.Treasury);
            Assert.Single(world.Loans);
            Assert.True(world.Loans[0].IsImf);

            // a second programme while the first is open is refused
            CommandResult again = simulation.Apply(new SimCommand(CommandType.TakeImfLoan, player, world.Tick, 0, -1, 0, 100, 0));
            Assert.Equal(CommandOutcome.RejectedNotAllowed, again.Outcome);

            // breaking the tax condition marks a missed payment on the programme
            me.TaxRate = 30;
            DebtSystem.Monthly(simulation);
            Assert.True(world.Loans[0].ConditionBreaches > 0, "the condition must be enforced");
        }

        [Fact]
        public void LoansSurviveASaveAndReload()
        {
            Simulation simulation = Modern(405);
            WorldState world = simulation.World;
            byte lender = world.PlayerNation;
            byte borrower = (byte)SimFixture.NationByTag(simulation.Map, "JOR");
            world.Nation(lender).Treasury = 500;
            simulation.Apply(new SimCommand(CommandType.LendToNation, lender, world.Tick, borrower, -1, 0, 150, 45));

            byte[] bytes = simulation.Save();
            Simulation loaded = Simulation.Load(bytes, ProvinceMap.Load(RepoPaths.ModernMapFile), new SimulationConfig());
            Assert.Single(loaded.World.Loans);
            Assert.Equal(150, loaded.World.Loans[0].Outstanding);
            Assert.Equal(45, loaded.World.Loans[0].RatePermille);
        }
    }
}
