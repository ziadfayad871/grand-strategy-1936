using System.Linq;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M32: the court only hears a breach, and the fine is a tenth of the breaker's treasury.</summary>
    public class M32_CourtTests
    {
        private static byte Other(WorldState world, byte player)
        {
            for (int i = 1; i < world.Nations.Length; i++) if (i != player) return (byte)i;
            return 0;
        }

        [Fact]
        public void ACaseNeedsABreach()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte other = Other(world, player);
            world.Nation(player).Treasury = 500;

            Assert.False(simulation.Apply(new SimCommand(CommandType.FileCourtCase, player, world.Tick, other)).Accepted);
        }

        [Fact]
        public void ABreachOpensACaseAndTheFineMoves()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte other = Other(world, player);
            NationState defendant = world.Nation(other);
            defendant.Treasury = 400;
            world.Nation(player).Treasury = 500;
            // the defendant broke a treaty against the player one day ago
            world.Events.Append(new SimEvent(world.Tick - 24, EventType.TreatyBroken, other, player, -1, -1, 0, -1, Visibility.Public));

            long breachTick;
            Assert.True(InternationalCourt.HasOpenCase(world, player, other, out breachTick));
            int before = world.Nation(player).Treasury;
            Assert.True(simulation.Apply(new SimCommand(CommandType.FileCourtCase, player, world.Tick, other)).Accepted);

            Assert.Equal(400 - 50, defendant.Treasury);   // a tenth of 400, but the minimum is 50
            Assert.Equal(before - InternationalCourt.FilingCost + 50, world.Nation(player).Treasury);
            Assert.Contains(world.Events.All, e => e.Type == EventType.CourtRuling && e.Actor == player && e.Target == other);
        }

        [Fact]
        public void AnOldBreachFallsOutsideTheWindow()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte other = Other(world, player);
            world.Events.Append(new SimEvent(world.Tick - InternationalCourt.CaseWindowTicks - 48, EventType.TreatyBroken, other, player, -1, -1, 0, -1, Visibility.Public));

            long breachTick;
            Assert.False(InternationalCourt.HasOpenCase(world, player, other, out breachTick));
        }
    }
}
