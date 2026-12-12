using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M38: embassies and mediation. An embassy costs money, buys goodwill now, and keeps buying a point
    /// a month while it stands; a third country carries a message only when we have an embassy there. Both
    /// survive a save.</summary>
    public class M38_EmbassyTests
    {
        private static SimCommand Command(CommandType type, byte actor, byte target, int amount = 0)
        {
            return new SimCommand(type, actor, 0, target, -1, -1, amount, 0);
        }

        [Fact]
        public void OpeningAnEmbassyCostsTreasuryAndBuysGoodwill()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 71);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int before = world.Relation(player.Id, 2);

            CommandResult result = simulation.Apply(Command(CommandType.OpenEmbassy, player.Id, 2));

            Assert.True(result.Accepted);
            Assert.Equal(500 - DiplomacySystem.EmbassyCost, player.Treasury);
            Assert.Equal(before + DiplomacySystem.EmbassyOpeningGain, world.Relation(player.Id, 2));
            Assert.NotNull(DiplomacySystem.Find(world, player.Id, 2));
        }

        [Fact]
        public void AnEmbassyMovesTheRelationshipEveryMonth()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 72);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            simulation.Apply(Command(CommandType.OpenEmbassy, player.Id, 2));
            int afterOpening = world.Relation(player.Id, 2);

            DiplomacySystem.MonthlyDrift(simulation);

            Assert.Equal(afterOpening + DiplomacySystem.EmbassyMonthlyDrift, world.Relation(player.Id, 2));
        }

        [Fact]
        public void AnEmbassyStopsAtTheCeiling()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 73);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            simulation.Apply(Command(CommandType.OpenEmbassy, player.Id, 2));
            world.SetRelation(player.Id, 2, DiplomacySystem.EmbassyCeiling);

            DiplomacySystem.MonthlyDrift(simulation);

            Assert.Equal(DiplomacySystem.EmbassyCeiling, world.Relation(player.Id, 2));
        }

        [Fact]
        public void ANationAtWarWillNotTakeAnEmbassy()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 74);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            player.AtWarWith.Add(2);

            CommandResult result = simulation.Apply(Command(CommandType.OpenEmbassy, player.Id, 2));

            Assert.False(result.Accepted);
            Assert.Equal(500, player.Treasury);
            Assert.Null(DiplomacySystem.Find(world, player.Id, 2));
        }

        [Fact]
        public void MediationNeedsAnEmbassyInTheGoBetween()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 75);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            world.SetRelation(3, 2, 30);
            int before = world.Relation(player.Id, 2);

            CommandResult refused = simulation.Apply(Command(CommandType.Mediate, player.Id, 2, 3));
            Assert.False(refused.Accepted);
            Assert.Equal(before, world.Relation(player.Id, 2));

            simulation.Apply(Command(CommandType.OpenEmbassy, player.Id, 3));
            CommandResult accepted = simulation.Apply(Command(CommandType.Mediate, player.Id, 2, 3));
            Assert.True(accepted.Accepted);
            Assert.Equal(before + DiplomacySystem.MediationGain, world.Relation(player.Id, 2));
        }

        [Fact]
        public void EmbassiesComeBackFromASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 76);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            simulation.Apply(Command(CommandType.OpenEmbassy, player.Id, 2));

            byte[] bytes = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.NotNull(DiplomacySystem.Find(loaded, player.Id, 2));
            Assert.Single(loaded.Embassies);
        }
    }
}
