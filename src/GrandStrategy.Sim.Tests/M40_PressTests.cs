using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Politics;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M40: the press runs on the state. A story appears only when the numbers that cause it do, it
    /// costs stability every month, and the government's two answers both cost something real.</summary>
    public class M40_PressTests
    {
        [Fact]
        public void AQuietCountryHasNoStory()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 91);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.TaxRate = 30;
            player.WarExhaustion = 0;

            PressSystem.Recompute(world, player);

            Assert.Empty(PressSystem.For(world, player.Id));
        }

        [Fact]
        public void HighTaxesPutPricesOnTheFrontPage()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 92);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.TaxRate = 70;

            PressSystem.Recompute(world, player);

            var stories = PressSystem.For(world, player.Id);
            Assert.Contains(stories, s => s.Kind == PressSystem.Prices);
        }

        [Fact]
        public void EveryStoryCostsAStabilityAMonth()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 93);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.TaxRate = 70;
            player.Stability = 60;

            PressSystem.Monthly(world);

            Assert.True(player.Stability < 60);
        }

        [Fact]
        public void AddressingTheCountryCostsMoneyAndClearsThePage()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 94);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.TaxRate = 70;
            player.Treasury = 500;
            PressSystem.Recompute(world, player);
            int before = player.Stability;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.AddressPress, player.Id, 0, 0, -1, -1, 0, 0));

            Assert.True(result.Accepted);
            Assert.Equal(500 - PressSystem.AddressCost, player.Treasury);
            Assert.Equal(before + PressSystem.AddressStability, player.Stability);
            Assert.Empty(PressSystem.For(world, player.Id));
        }

        [Fact]
        public void MuzzlingCostsTheCountryItsName()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 95);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.TaxRate = 70;
            player.Treasury = 500;
            PressSystem.Recompute(world, player);
            double before = player.ReputationScore();

            CommandResult result = simulation.Apply(new SimCommand(CommandType.MuzzlePress, player.Id, 0, 0, -1, -1, 0, 0));

            Assert.True(result.Accepted);
            Assert.Equal(1, player.PressMuzzles);
            Assert.True(player.ReputationScore() < before);
            Assert.Empty(PressSystem.For(world, player.Id));
        }
    }
}
