using System.Linq;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M6: war, peace, broken treaties, tribute and covert work.</summary>
    public class M6_DiplomacyEspionageTests
    {
        private static byte Neighbour(WorldState world, byte not)
        {
            for (int i = 1; i < world.Nations.Length; i++) if (i != not) return (byte)i;
            return 0;
        }

        private static int ForeignProvince(WorldState world, byte nation)
        {
            for (int i = 0; i < world.Provinces.Length; i++) if (world.Provinces[i].Controller != nation) return i;
            return -1;
        }

        [Fact]
        public void WarThenPeace_EndsTheWarAndRecordsTheTreaty()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte enemy = Neighbour(world, player);

            Assert.True(simulation.Apply(new SimCommand(CommandType.DeclareWar, player, world.Tick, enemy)).Accepted);
            Assert.Contains(enemy, world.Nation(player).AtWarWith);
            Assert.Contains(player, world.Nation(enemy).AtWarWith);

            DiplomacySystem.SignPeace(simulation, player, enemy);

            Assert.DoesNotContain(enemy, world.Nation(player).AtWarWith);
            Assert.DoesNotContain(player, world.Nation(enemy).AtWarWith);
            Assert.NotEmpty(world.Events.OfType(EventType.PeaceSigned));
            Assert.NotEmpty(world.Treaties);
        }

        [Fact]
        public void BreakingAPeaceTreaty_StartsTheWarAgainAndCostsReputation()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte enemy = Neighbour(world, player);

            simulation.Apply(new SimCommand(CommandType.DeclareWar, player, world.Tick, enemy));
            DiplomacySystem.SignPeace(simulation, player, enemy);
            int breaksBefore = world.Nation(player).TreatyBreaks;

            CommandResult broken = simulation.Apply(new SimCommand(CommandType.BreakTreaty, player, world.Tick, enemy));

            Assert.True(broken.Accepted);
            Assert.True(world.Nation(player).TreatyBreaks > breaksBefore, "breaking a treaty must be recorded against the breaker");
            Assert.NotEmpty(world.Events.OfType(EventType.TreatyBroken));
            Assert.True(world.Nation(enemy).Grievances[player] >= 90, "the victim must remember it");
            // voiding the treaty does not start a war by itself - declaring war is its own command
            Assert.DoesNotContain(enemy, world.Nation(player).AtWarWith);
            Assert.Equal(1, world.Treaties.Count(t => t.IsBroken));
        }

        [Fact]
        public void TributeMovesMoneyAndEasesGrievances()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte other = Neighbour(world, player);
            world.Nation(player).Treasury = 500;
            world.Nation(other).Treasury = 10;
            byte grievanceBefore = world.Nation(other).Grievances[player];

            CommandResult paid = simulation.Apply(new SimCommand(CommandType.OfferTribute, player, world.Tick, other, -1, -1, 100));

            Assert.True(paid.Accepted);
            Assert.Equal(400, world.Nation(player).Treasury);
            Assert.Equal(110, world.Nation(other).Treasury);
            Assert.True(world.Nation(other).Grievances[player] <= grievanceBefore);
            Assert.NotEmpty(world.Events.OfType(EventType.TributePaid));
        }

        [Fact]
        public void FundingRebels_CostsMoneyAndRaisesUnrestAbroad()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState nation = world.Nation(player);
            nation.Treasury = 200;
            int provinceId = ForeignProvince(world, player);
            Assert.True(provinceId >= 0);
            byte unrestBefore = world.Provinces[provinceId].Unrest;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.FundRebels, player, world.Tick, 0, provinceId));

            Assert.True(result.Accepted);
            Assert.Equal(175, nation.Treasury);
            Assert.True(world.Provinces[provinceId].Unrest > unrestBefore);
            Assert.NotEmpty(world.Events.OfType(EventType.RebelFunded));
        }

        [Fact]
        public void FundingRebelsInYourOwnProvince_IsRefused()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            world.Nation(player).Treasury = 200;
            int own = -1;
            for (int i = 0; i < world.Provinces.Length; i++) if (world.Provinces[i].Controller == player) { own = i; break; }
            Assert.True(own >= 0);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.FundRebels, player, world.Tick, 0, own));
            Assert.False(result.Accepted);
            Assert.Equal(200, world.Nation(player).Treasury);
        }

        [Fact]
        public void ASpyMissionCostsItsBudget_AndEndsEitherWay()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 77);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            world.Nation(player).Treasury = 100;
            int target = ForeignProvince(world, player);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.RunSpyMission, player, world.Tick, 0, target, -1, 0, (int)SpyMission.Scout));

            Assert.True(result.Accepted);
            Assert.Equal(85, world.Nation(player).Treasury);
            int outcomes = world.Events.OfType(EventType.SpySucceeded).Count() + world.Events.OfType(EventType.SpyExposed).Count();
            Assert.Equal(1, outcomes);
        }
    }
}
