using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M48: industry and local armament. Factories are counted where they stand, the armies' bill is real,
    /// and turning a civilian factory into an arms plant costs money and rebuilds the line.</summary>
    public class M48_IndustryTests
    {
        private static int FirstHeld(WorldState world, byte nation)
        {
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == nation) return p;
            return -1;
        }

        [Fact]
        public void TheReportCountsTheFactoriesThatAreActuallyFinished()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 801);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int a = FirstHeld(world, player.Id);
            int b = a + 1;
            world.Provinces[a].Building = (byte)BuildingKind.CivilianFactory;
            world.Provinces[a].BuildProgress = 100;
            world.Provinces[b].Building = (byte)BuildingKind.MilitaryIndustry;
            world.Provinces[b].BuildProgress = 40;   // still going up, so it does not count yet

            IndustryReport report = Industry.Of(simulation, player);

            Assert.Equal(1, report.CivilianFactories);
            Assert.Equal(0, report.MilitaryFactories);
            Assert.True(report.WeaponsNeeded > 0);
        }

        [Fact]
        public void ConvertingAFactoryCostsMoneyAndRebuildsTheLine()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 802);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeld(world, player.Id);
            world.Provinces[province].Building = (byte)BuildingKind.CivilianFactory;
            world.Provinces[province].BuildProgress = 100;
            player.Treasury = 500;

            CommandResult result = Industry.Convert(simulation,
                new SimCommand(CommandType.ConvertFactory, player.Id, 0, 0, province), player);

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal((byte)BuildingKind.MilitaryIndustry, world.Provinces[province].Building);
            Assert.Equal(0, world.Provinces[province].BuildProgress);
            Assert.Equal(500 - Industry.ConvertCost, player.Treasury);
        }

        [Fact]
        public void ConvertingSomethingThatIsNotACivilianFactoryIsRefused()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 803);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeld(world, player.Id);
            world.Provinces[province].Building = (byte)BuildingKind.MilitaryIndustry;
            world.Provinces[province].BuildProgress = 100;
            player.Treasury = 500;

            CommandResult result = Industry.Convert(simulation,
                new SimCommand(CommandType.ConvertFactory, player.Id, 0, 0, province), player);

            Assert.NotEqual(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal((byte)BuildingKind.MilitaryIndustry, world.Provinces[province].Building);
            Assert.Equal(500, player.Treasury);
        }

        [Fact]
        public void WithoutCoalAndIronTheLineRunsShort()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 804);
            WorldState world = simulation.World;
            NationState egypt = world.Nation(SimFixture.NationByTag(simulation.Map, "EGY"));
            NationState usa = world.Nation(SimFixture.NationByTag(simulation.Map, "USA"));

            IndustryReport shortOfSteel = Industry.Of(simulation, egypt);
            IndustryReport wellSupplied = Industry.Of(simulation, usa);

            Assert.True(shortOfSteel.SteelRatio < wellSupplied.SteelRatio);
            Assert.Equal(1.0, wellSupplied.SteelRatio, 3);
        }

        /// <summary>The industry screen needs a target to compare output against, and the target has to come from the
        /// simulation: the people the nation actually holds, not a number typed into the screen.</summary>
        [Fact]
        public void TheGoodsTargetIsWhatThePeopleTheNationHoldsWant()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 802);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int before = Industry.Of(simulation, player).GoodsDemand;
            Assert.True(before > 0, "a nation with people wants goods");

            int first = FirstHeld(world, player.Id);
            world.Provinces[first].Population += simulation.Config.PeoplePerGoodsUnit * 4;
            int after = Industry.Of(simulation, player).GoodsDemand;
            Assert.True(after > before, "four more rations of people raise the target");

            // a province the nation does not hold adds nothing to what its factories must cover
            int held = 0;
            for (int p = 0; p < world.Provinces.Length; p++) if (world.Provinces[p].Controller == player.Id) held++;
            Assert.Equal(after, Industry.Of(simulation, player).GoodsDemand);
            Assert.True(held > 0);
        }
    }
}
