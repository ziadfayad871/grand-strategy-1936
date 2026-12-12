using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M41: the central bank. Prices walk toward what the rate and the deficit set, running prices take
    /// a cut of the money the treasury collects, and the lever itself is the player's.</summary>
    public class M41_CentralBankTests
    {
        [Fact]
        public void ARateAboveNeutralPullsPricesDown()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 101);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.InterestRate = 14;
            player.Inflation = 20;

            CentralBank.Monthly(world);

            Assert.True(player.Inflation < 20);
        }

        [Fact]
        public void DeficitSpendingPushesPricesUp()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 102);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.InterestRate = CentralBank.NeutralRate;
            player.Inflation = 0;
            player.Treasury = -500;

            CentralBank.Monthly(world);

            Assert.True(player.Inflation > 0);
        }

        [Fact]
        public void RunningPricesEatTheIncomeTheTreasuryCollects()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 103);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Inflation = 0;
            double clean = CentralBank.IncomeMultiplier(world, player.Id);
            player.Inflation = 20;
            double inflated = CentralBank.IncomeMultiplier(world, player.Id);

            Assert.Equal(1.0, clean, 3);
            Assert.Equal(0.9, inflated, 3);
        }

        [Fact]
        public void HighInflationCostsAStabilityAMonth()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 104);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.InterestRate = 0;
            player.Inflation = 30;
            player.Stability = 60;

            CentralBank.Monthly(world);

            Assert.Equal(59, player.Stability);
        }

        [Fact]
        public void TheRateIsThePlayersAndOnlyWithinTheBand()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 105);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);

            CommandResult accepted = simulation.Apply(new SimCommand(CommandType.SetInterestRate, player.Id, 0, 0, -1, -1, 12, 0));
            Assert.True(accepted.Accepted);
            Assert.Equal(12, player.InterestRate);

            CommandResult refused = simulation.Apply(new SimCommand(CommandType.SetInterestRate, player.Id, 0, 0, -1, -1, 30, 0));
            Assert.False(refused.Accepted);
            Assert.Equal(12, player.InterestRate);
        }
    }
}
