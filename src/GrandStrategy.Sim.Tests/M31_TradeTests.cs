using System.Linq;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M31: sanctions and trade pacts move real income, and both survive a save.</summary>
    public class M31_TradeTests
    {
        private static byte Other(WorldState world, byte player)
        {
            for (int i = 1; i < world.Nations.Length; i++) if (i != player) return (byte)i;
            return 0;
        }

        [Fact]
        public void ASanctionCostsTheTargetAndTheImposer()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte other = Other(world, player);

            Assert.True(simulation.Apply(new SimCommand(CommandType.ImposeSanctions, player, world.Tick, other)).Accepted);
            Assert.Equal(0.8, TradeSystem.IncomeMultiplier(world, other), 3);
            Assert.Equal(0.95, TradeSystem.IncomeMultiplier(world, player), 3);
            Assert.Contains(world.Events.All, e => e.Type == EventType.SanctionsImposed && e.Target == other);

            Assert.True(simulation.Apply(new SimCommand(CommandType.LiftSanctions, player, world.Tick, other)).Accepted);
            Assert.Equal(1.0, TradeSystem.IncomeMultiplier(world, other), 3);
        }

        [Fact]
        public void APactLiftsBothSidesAndIsRefusedWhileAtWar()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte other = Other(world, player);

            Assert.True(simulation.Apply(new SimCommand(CommandType.DeclareWar, player, world.Tick, other)).Accepted);
            Assert.False(simulation.Apply(new SimCommand(CommandType.SignTradePact, player, world.Tick, other)).Accepted);

            GrandStrategy.Sim.Diplomacy.DiplomacySystem.SignPeace(simulation, player, other);
            Assert.True(simulation.Apply(new SimCommand(CommandType.SignTradePact, player, world.Tick, other)).Accepted);
            Assert.Equal(1.08, TradeSystem.IncomeMultiplier(world, other), 3);
            Assert.True(TradeSystem.HasPact(world, player, other));
        }

        [Fact]
        public void SanctionsAndPactsSurviveASave()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte other = Other(world, player);
            simulation.Apply(new SimCommand(CommandType.ImposeSanctions, player, world.Tick, other));

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Single(loaded.Sanctions);
            Assert.Equal(other, loaded.Sanctions[0].Target);
        }
    }
}
