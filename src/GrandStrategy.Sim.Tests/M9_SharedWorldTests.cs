using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Hosting;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M9: a shared world where each friend claims one nation and orders land on the next tick.</summary>
    public class M9_SharedWorldTests
    {
        [Fact]
        public void ANationCanOnlyBeClaimedOnce()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 14);
            SharedWorldHost host = new SharedWorldHost(simulation);
            byte nation = simulation.World.PlayerNation;

            Assert.True(host.Claim(nation, "ziad", out _));
            Assert.True(simulation.World.Nation(nation).IsHumanControlled);
            Assert.False(host.Claim(nation, "someone else", out string reason));
            Assert.False(string.IsNullOrEmpty(reason));
        }

        [Fact]
        public void AnOrderFromAClaimedNationIsAppliedOnTheNextTick()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 15);
            SharedWorldHost host = new SharedWorldHost(simulation);
            byte nation = simulation.World.PlayerNation;
            host.Claim(nation, "ziad", out _);

            host.Submit(nation, new SimCommand(CommandType.SetTaxRate, nation, simulation.World.Tick, 0, -1, -1, 37), "ziad");
            Assert.Single(host.PendingOrders);

            host.AdvanceTo(simulation.World.Tick + 5, 5);

            Assert.Empty(host.PendingOrders);
            Assert.Equal(37, simulation.World.Nation(nation).TaxRate);
        }

        [Fact]
        public void AnOrderForAnUnclaimedNationIsNotApplied()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 16);
            SharedWorldHost host = new SharedWorldHost(simulation);
            byte nation = simulation.World.PlayerNation;
            byte taxBefore = simulation.World.Nation(nation).TaxRate;

            host.Submit(nation, new SimCommand(CommandType.SetTaxRate, nation, simulation.World.Tick, 0, -1, -1, 60), "stranger");
            host.AdvanceTo(simulation.World.Tick + 5, 5);

            Assert.Equal(taxBefore, simulation.World.Nation(nation).TaxRate);
        }
    }
}
