using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M36: the two country-level moves the country card offers. Courting a nation costs money and buys
    /// goodwill; propaganda costs money, costs the target stability and costs us the relation.</summary>
    public class M36_CountryActionTests
    {
        private static SimCommand Command(CommandType type, byte actor, byte target)
        {
            return new SimCommand(type, actor, 0, target, -1, -1, 0, 0);
        }

        [Fact]
        public void CourtingANationSpendsTreasuryAndRaisesTheRelation()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 51);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int before = world.Relation(player.Id, 2);

            CommandResult result = simulation.Apply(Command(CommandType.ImproveRelations, player.Id, 2));

            Assert.True(result.Accepted);
            Assert.Equal(500 - DiplomacySystem.ImproveRelationsCost, player.Treasury);
            Assert.Equal(before + DiplomacySystem.ImproveRelationsGain, world.Relation(player.Id, 2));
        }

        [Fact]
        public void CourtingWithoutTheMoneyIsRefusedAndChangesNothing()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 52);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = DiplomacySystem.ImproveRelationsCost - 1;
            int before = world.Relation(player.Id, 2);

            CommandResult result = simulation.Apply(Command(CommandType.ImproveRelations, player.Id, 2));

            Assert.False(result.Accepted);
            Assert.Equal(DiplomacySystem.ImproveRelationsCost - 1, player.Treasury);
            Assert.Equal(before, world.Relation(player.Id, 2));
        }

        [Fact]
        public void PropagandaLowersTheirStabilityAndOurRelation()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 53);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState target = world.Nation(2);
            player.Treasury = 500;
            target.Stability = 60;
            world.SetRelation(player.Id, target.Id, 20);

            CommandResult result = simulation.Apply(Command(CommandType.Propaganda, player.Id, target.Id));

            Assert.True(result.Accepted);
            Assert.Equal(500 - DiplomacySystem.PropagandaCost, player.Treasury);
            Assert.Equal(60 - DiplomacySystem.PropagandaStabilityLoss, target.Stability);
            Assert.Equal(20 - DiplomacySystem.PropagandaRelationLoss, world.Relation(player.Id, target.Id));
        }

        [Fact]
        public void PropagandaIsRefusedAgainstANationWeAreAtWarWith()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 54);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState target = world.Nation(2);
            player.Treasury = 500;
            player.AtWarWith.Add(target.Id);
            target.Stability = 60;

            CommandResult result = simulation.Apply(Command(CommandType.Propaganda, player.Id, target.Id));

            Assert.False(result.Accepted);
            Assert.Equal(500, player.Treasury);
            Assert.Equal(60, target.Stability);
        }
    }
}
