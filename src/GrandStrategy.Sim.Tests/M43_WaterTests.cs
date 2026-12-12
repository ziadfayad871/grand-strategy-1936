using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M43: water and dams. A dam waters the province it stands in, takes a little from the province next
    /// door, and does nothing at all until it is finished.</summary>
    public class M43_WaterTests
    {
        private static int FirstHeldProvince(WorldState world, byte nation)
        {
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == nation) return p;
            return -1;
        }

        [Fact]
        public void ADamWatersTheProvinceItStandsIn()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 301);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            int province = FirstHeldProvince(world, player);
            Assert.True(province >= 0);
            double before = ProductionSystem.WaterOutput(simulation, world.Provinces[province]);

            world.Provinces[province].Building = (byte)BuildingKind.Dam;
            world.Provinces[province].BuildProgress = 100;
            double after = ProductionSystem.WaterOutput(simulation, world.Provinces[province]);

            Assert.True(after > before);
            Assert.Equal(before * ProductionSystem.DamOwnBonus, after, 4);
        }

        [Fact]
        public void AnUnfinishedDamDoesNothing()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 302);
            WorldState world = simulation.World;
            int province = FirstHeldProvince(world, world.PlayerNation);
            double before = ProductionSystem.WaterOutput(simulation, world.Provinces[province]);

            world.Provinces[province].Building = (byte)BuildingKind.Dam;
            world.Provinces[province].BuildProgress = 40;
            double after = ProductionSystem.WaterOutput(simulation, world.Provinces[province]);

            Assert.Equal(before, after, 4);
        }

        [Fact]
        public void TheProvinceNextToADamLosesWater()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 303);
            WorldState world = simulation.World;
            int province = -1, neighbour = -1;
            for (int p = 0; p < world.Provinces.Length && province < 0; p++)
            {
                if (world.Provinces[p].Controller != world.PlayerNation) continue;
                int[] next = simulation.Map.Neighbors(p);
                for (int k = 0; k < next.Length; k++)
                {
                    if (world.Provinces[next[k]].Controller != world.PlayerNation) continue;
                    province = p; neighbour = next[k];
                    break;
                }
            }
            Assert.True(province >= 0 && neighbour >= 0);
            double before = ProductionSystem.WaterOutput(simulation, world.Provinces[neighbour]);

            world.Provinces[province].Building = (byte)BuildingKind.Dam;
            world.Provinces[province].BuildProgress = 100;
            double after = ProductionSystem.WaterOutput(simulation, world.Provinces[neighbour]);

            Assert.True(after < before);
            Assert.Equal(before * ProductionSystem.DamNeighbourCost, after, 4);
        }

        [Fact]
        public void TheReportCountsTheDamsAndTheThirstiestProvinces()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 304);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int province = FirstHeldProvince(world, player.Id);
            world.Provinces[province].Building = (byte)BuildingKind.Dam;
            world.Provinces[province].BuildProgress = 100;

            WaterReport report = WaterSystem.Of(simulation, player);

            Assert.Equal(1, report.Dams.Count);
            Assert.Equal(province, report.Dams[0].Id);
            Assert.True(report.Need > 0);
            Assert.True(report.Supply > 0);
            Assert.InRange(report.Percent, 0, 100);
            Assert.True(report.Stressed.Count > 0);
            Assert.True(report.Stressed.Count <= 3);
        }
    }
}
