using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M51: the people's memory. What happened in a province is remembered, it keeps a floor under unrest,
    /// and the anger at the nation that did it is reported as it stands.</summary>
    public class M51_PeopleMemoryTests
    {
        private static int FirstHeld(WorldState world, byte nation)
        {
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == nation) return p;
            return -1;
        }

        [Fact]
        public void AProvinceThatRemembersAnOccupationDoesNotSettleBelowItsMemory()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 1101);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeld(world, player.Id);
            world.Tick = 500;
            world.Provinces[province].Unrest = 5;
            world.Provinces[province].OccupiedSince = world.Tick - 1;   // taken last month, still remembered
            world.Provinces[province].OccupiedFrom = player.Id;

            PeopleMemory.Monthly(simulation);

            Assert.True(world.Provinces[province].Unrest > 5);
            Assert.True(world.Provinces[province].Unrest <= PeopleMemory.UnrestFloor);
        }

        [Fact]
        public void AnOldOccupationIsForgottenByTheFloor()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 1102);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeld(world, player.Id);
            world.Provinces[province].Unrest = 5;
            world.Provinces[province].OccupiedSince = world.Tick - (PeopleMemory.MonthsOfLivingMemory + 2) * simulation.Config.EconomyTicks;

            PeopleMemory.Monthly(simulation);

            Assert.Equal(5, world.Provinces[province].Unrest);
        }

        [Fact]
        public void TheReportCarriesTheRecentLinesAndTheGrievances()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 1103);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeld(world, player.Id);
            world.Provinces[province].Memory.Add(new ProvinceMemoryEntry(world.Tick, ProvinceMemoryKind.Occupied, 2, player.Id, province));
            player.Grievances[2] = 70;
            player.Grievances[3] = 20;

            PeopleMemoryReport report = PeopleMemory.Of(simulation, player);

            Assert.True(report.Recent.Count > 0);
            Assert.Equal(world.Provinces[province].Name, report.Recent[0].ProvinceName);
            Assert.True(report.Grievances.Count >= 2);
            Assert.Equal(2, report.Grievances[0].Key.Id);
            Assert.True(report.Grievances[0].Value >= report.Grievances[1].Value);
        }
    }
}
