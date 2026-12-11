using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M33: a recruitment order carries its size, its bill and its commander.</summary>
    public class M33_RecruitOrderTests
    {
        private static Simulation World(ulong seed)
        {
            Simulation simulation = SimFixture.NewSimulation(seed: seed);
            simulation.World.Paused = false;
            return simulation;
        }

        [Fact]
        public void TheBillRisesWithTheSizeHePicks()
        {
            Simulation simulation = World(501);
            SimulationConfig config = simulation.Config;
            int smallTreasury, smallManpower, bigTreasury, bigManpower;
            Simulation.RecruitQuote(config, 5, out smallTreasury, out smallManpower);
            Simulation.RecruitQuote(config, 50, out bigTreasury, out bigManpower);

            Assert.True(bigTreasury > smallTreasury, "fifty thousand men must cost more than five");
            Assert.Equal(5, smallManpower);
            Assert.Equal(50, bigManpower);
        }

        [Fact]
        public void HeIsChargedTheQuotedPriceAndNoMore()
        {
            Simulation simulation = World(502);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            player.Treasury = 5000;
            player.Manpower = 500;
            int cost, manpower;
            Simulation.RecruitQuote(simulation.Config, 20, out cost, out manpower);
            int before = player.Treasury;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.RecruitArmy, player.Id,
                simulation.World.Tick, 0, player.CapitalProvince, -1, 20));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(before - cost, player.Treasury);
        }

        [Fact]
        public void AnOrderTooBigForHisTreasuryIsRefused()
        {
            Simulation simulation = World(503);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            player.Treasury = 1;
            int armies = simulation.World.Armies.Count;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.RecruitArmy, player.Id,
                simulation.World.Tick, 0, player.CapitalProvince, -1, 100));

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Equal(armies, simulation.World.Armies.Count);
        }

        [Fact]
        public void TheCommanderHeNamesLeadsTheNewArmy()
        {
            Simulation simulation = World(504);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            player.Treasury = 5000;
            player.Manpower = 500;
            General mine = null;
            for (int g = 0; g < simulation.World.Generals.Count; g++)
                if (simulation.World.Generals[g].Nation == player.Id) { mine = simulation.World.Generals[g]; break; }
            Assert.NotNull(mine);

            simulation.Apply(new SimCommand(CommandType.RecruitArmy, player.Id, simulation.World.Tick, 0,
                player.CapitalProvince, -1, 10, mine.Id));

            Army led = null;
            for (int a = 0; a < simulation.World.Armies.Count; a++)
                if (simulation.World.Armies[a].GeneralId == mine.Id) led = simulation.World.Armies[a];
            Assert.NotNull(led);
            Assert.Equal(player.Id, led.Nation);
        }

        [Fact]
        public void AnArmyWithoutACommanderStaysWithoutOne()
        {
            Simulation simulation = World(505);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            player.Treasury = 5000;
            player.Manpower = 500;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.RecruitArmy, player.Id,
                simulation.World.Tick, 0, player.CapitalProvince, -1, 10, 0));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Army last = simulation.World.Armies[simulation.World.Armies.Count - 1];
            Assert.Equal(-1, last.GeneralId);
        }
    }
}
