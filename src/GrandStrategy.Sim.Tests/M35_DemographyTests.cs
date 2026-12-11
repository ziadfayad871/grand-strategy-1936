using System;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M35: population is a model, not a flat rate. Food, water, health, stability, jobs, war and
    /// emigration each push the monthly rate, and the province keeps both the rate and the reason.</summary>
    public class M35_DemographyTests
    {
        private static Simulation New(ulong seed)
        {
            ProvinceMap map = ProvinceMap.Load(RepoPaths.ModernMapFile);
            return Simulation.CreateNew(map, seed, new SimulationConfig(), SimFixture.NationByTag(map, "EGY"));
        }

        private static int FirstOwnedProvince(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller == world.PlayerNation) return i;
            return -1;
        }

        [Fact]
        public void AFedStableProvinceGrowsAndSaysWhy()
        {
            Simulation simulation = New(501);
            WorldState world = simulation.World;
            int id = FirstOwnedProvince(simulation);
            ProvinceState province = world.Provinces[id];
            NationState nation = world.Nation(province.Controller);
            nation.Stability = 80;
            province.Food = province.Population;
            province.Water = province.Population;
            province.Goods = province.Population;
            province.Unrest = 0;
            int before = province.Population;

            Demography.Monthly(simulation);
            Assert.True(province.Population > before, "a fed province grows: " + province.Population + " vs " + before);
            Assert.True(province.GrowthPermille > 0);
            Assert.NotEqual(GrowthReason.None, province.GrowthReason);
        }

        [Fact]
        public void HungerAndThirstShrinkItAndNameTheReason()
        {
            Simulation simulation = New(502);
            WorldState world = simulation.World;
            int id = FirstOwnedProvince(simulation);
            ProvinceState province = world.Provinces[id];
            province.Food = 0;
            province.Water = 0;
            int before = province.Population;
            Demography.Monthly(simulation);
            Assert.True(province.Population < before, "shortage costs people: pop=" + province.Population + " before=" + before + " permille=" + province.GrowthPermille + " reason=" + province.GrowthReason);
            Assert.True(province.GrowthPermille < 0);
            Assert.True(province.GrowthReason == GrowthReason.Water || province.GrowthReason == GrowthReason.Food);
        }

        [Fact]
        public void AWarKillsAndIsNamedAsTheReason()
        {
            Simulation simulation = New(503);
            WorldState world = simulation.World;
            int id = FirstOwnedProvince(simulation);
            ProvinceState province = world.Provinces[id];
            NationState nation = world.Nation(province.Controller);
            province.Food = province.Population;
            province.Water = province.Population;
            province.Goods = province.Population;
            nation.Stability = 80;
            nation.WarExhaustion = 90;
            nation.AtWarWith.Add((byte)SimFixture.NationByTag(simulation.Map, "LBY"));
            int before = province.Population;

            Demography.Monthly(simulation);
            Assert.True(province.Population < before, "a long war costs people");
            Assert.Equal(GrowthReason.War, province.GrowthReason);
        }

        [Fact]
        public void UnrestEmptiesTheProvince()
        {
            Simulation simulation = New(504);
            WorldState world = simulation.World;
            int id = FirstOwnedProvince(simulation);
            ProvinceState province = world.Provinces[id];
            world.Nation(province.Controller).Stability = 70;
            province.Unrest = 95;
            int before = province.Population;
            Demography.Monthly(simulation);
            Assert.True(province.Population < before, "unrest empties: pop=" + province.Population + " before=" + before + " permille=" + province.GrowthPermille + " reason=" + province.GrowthReason);
            Assert.Equal(GrowthReason.Emigration, province.GrowthReason);
        }

        [Fact]
        public void TheRateNeverRunsAwayAndTheWorldStaysStable()
        {
            Simulation simulation = New(505);
            for (int month = 0; month < 12; month++) Demography.Monthly(simulation);
            WorldState world = simulation.World;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                Assert.InRange(province.GrowthPermille, (sbyte)-Demography.MaxLossPermille, (sbyte)Demography.MaxGrowthPermille);
                Assert.True(province.Population >= 1);
            }
        }
    }
}
