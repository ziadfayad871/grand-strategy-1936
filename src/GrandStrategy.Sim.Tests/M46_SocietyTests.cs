using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M46: schools and hospitals. Literacy and health are province numbers, the government pays for them
    /// every month, and the money shows up in what people can read, how fast they grow and how fast research moves.</summary>
    public class M46_SocietyTests
    {
        private static int FirstHeld(WorldState world, byte nation)
        {
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == nation) return p;
            return -1;
        }

        [Fact]
        public void TheCountryStartsWithItsOwnFigures()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 601);
            WorldState world = simulation.World;
            NationState egypt = world.Nation(SimFixture.NationByTag(simulation.Map, "EGY"));
            NationState britain = world.Nation(SimFixture.NationByTag(simulation.Map, "GBR"));

            Assert.True(Society.LiteracyOf(world, britain.Id) > Society.LiteracyOf(world, egypt.Id));
            Assert.InRange(Society.LiteracyOf(world, egypt.Id), 10, 30);
        }

        [Fact]
        public void SpendingAboveTheLineRaisesLiteracyAndCostsMoney()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 602);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeld(world, player.Id);
            world.Provinces[province].Literacy = 20;
            player.EducationSpend = 25;
            player.HealthSpend = 25;
            player.Treasury = 100000;
            int before = world.Provinces[province].Literacy;
            int cost = Society.MonthlyCost(world, player);
            int treasury = player.Treasury;

            Society.Monthly(simulation);

            Assert.True(cost > 0);
            Assert.Equal(treasury - cost, player.Treasury);
            Assert.True(world.Provinces[province].Literacy > before);
        }

        [Fact]
        public void AnUnpaidBillBuysNothing()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 603);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeld(world, player.Id);
            world.Provinces[province].Literacy = 40;
            world.Provinces[province].Health = 40;
            player.EducationSpend = 30;
            player.HealthSpend = 30;
            player.Treasury = 0;

            Society.Monthly(simulation);

            Assert.True(world.Provinces[province].Literacy < 40);
            Assert.Equal(0, player.Treasury);
        }

        [Fact]
        public void ALiterateCountryResearchesFaster()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 604);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == player.Id) world.Provinces[p].Literacy = 10;
            int slow = GrandStrategy.Sim.Science.ResearchSystem.PointsPerMonth(world, player.Id);
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == player.Id) world.Provinces[p].Literacy = 90;

            Assert.True(GrandStrategy.Sim.Science.ResearchSystem.PointsPerMonth(world, player.Id) > slow);
        }

        [Fact]
        public void LiteracyHealthAndSpendingSurviveASaveAndLoad()
        {
            Simulation original = SimFixture.NewSimulation(seed: 605);
            WorldState world = original.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeld(world, player.Id);
            world.Provinces[province].Literacy = 66;
            world.Provinces[province].Health = 55;
            player.EducationSpend = 22;
            player.HealthSpend = 18;

            Simulation restored = Simulation.Load(original.Save(), SimFixture.Map, new SimulationConfig());

            Assert.Equal(66, restored.World.Provinces[province].Literacy);
            Assert.Equal(55, restored.World.Provinces[province].Health);
            Assert.Equal(22, restored.World.Nation(restored.World.PlayerNation).EducationSpend);
            Assert.Equal(18, restored.World.Nation(restored.World.PlayerNation).HealthSpend);
            Assert.Equal(original.Save(), restored.Save());
        }
    }
}
