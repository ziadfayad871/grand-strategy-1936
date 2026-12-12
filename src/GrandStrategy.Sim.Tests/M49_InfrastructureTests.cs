using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M49: infrastructure. Roads and railways are counted where they are finished, and the march bonus the
    /// army actually gets comes from the same table the movement system reads.</summary>
    public class M49_InfrastructureTests
    {
        private static int HeldProvince(WorldState world, byte nation, int skip)
        {
            int seen = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Controller != nation) continue;
                if (seen++ == skip) return p;
            }
            return -1;
        }

        [Fact]
        public void RoadsAndRailwaysAreCountedOnlyWhenTheyAreFinished()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 901);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int a = HeldProvince(world, player.Id, 0);
            int b = HeldProvince(world, player.Id, 1);
            world.Provinces[a].Building = (byte)BuildingKind.Roads;
            world.Provinces[a].BuildProgress = 100;
            world.Provinces[b].Building = (byte)BuildingKind.Railway;
            world.Provinces[b].BuildProgress = 50;

            InfrastructureReport report = Infrastructure.Of(simulation, player);

            Assert.Equal(1, report.Roads);
            Assert.Equal(0, report.Railways);
            Assert.Equal(world.CountProvincesOf(player.Id), report.Provinces);
        }

        [Fact]
        public void TheMarchBonusRisesWithTheRoads()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 902);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int before = Infrastructure.Of(simulation, player).AverageMarch;

            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Controller != player.Id) continue;
                world.Provinces[p].Building = (byte)BuildingKind.Railway;
                world.Provinces[p].BuildProgress = 100;
            }

            int after = Infrastructure.Of(simulation, player).AverageMarch;
            Assert.True(after > before);
            Assert.Equal(100, after);
        }

        [Fact]
        public void TheWeakestProvincesAreTheOnesWithTheLeastSupply()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 903);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = HeldProvince(world, player.Id, 0);
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == player.Id) world.Provinces[p].SupplyLevel = 80;
            world.Provinces[province].SupplyLevel = 5;

            InfrastructureReport report = Infrastructure.Of(simulation, player);

            Assert.True(report.Weakest.Count > 0);
            Assert.Equal(province, report.Weakest[0].Id);
            Assert.True(report.AverageSupply < 80);
        }
    }
}
