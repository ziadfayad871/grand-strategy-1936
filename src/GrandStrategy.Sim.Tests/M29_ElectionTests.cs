using System.Linq;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Politics;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M29: a republic votes, a monarchy does not, and the vote follows the state of the country.</summary>
    public class M29_ElectionTests
    {
        [Fact]
        public void EveryNationHasAParliamentThatAddsUpToAHundred()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                int total = 0;
                for (int p = 0; p < Parties.Count; p++) total += world.Nations[i].PartyShare[p];
                Assert.Equal(100, total);
            }
        }

        [Fact]
        public void ARepublicHoldsItsElectionWhenTheTermEnds()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Government = Government.Republic;
            player.NextElectionTick = world.Tick + 1;
            byte before = player.RulingParty;

            simulation.AdvanceOneTick();
            simulation.AdvanceOneTick();

            Assert.Contains(world.Events.All, e => e.Type == EventType.ElectionHeld && e.Actor == player.Id);
            Assert.True(player.NextElectionTick > world.Tick);
            Assert.True(player.RulingParty < Parties.Count);
        }

        [Fact]
        public void AMonarchyNeverHoldsAnElection()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Government = Government.Monarchy;
            player.NextElectionTick = world.Tick + 1;

            for (int i = 0; i < 10; i++) simulation.AdvanceOneTick();

            Assert.DoesNotContain(world.Events.All, e => e.Type == EventType.ElectionHeld && e.Actor == player.Id);
        }
    }
}
