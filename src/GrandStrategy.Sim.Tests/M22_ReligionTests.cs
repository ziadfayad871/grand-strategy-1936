using System;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M22: the map's real per-province faith shares reach the world, a province that does not share
    /// its ruler's faith grows restless, and unrest costs the treasury money.</summary>
    public class M22_ReligionTests
    {
        /// <summary>The religion shares come from the present-day demography sources, so these tests run on the
        /// 2026 map, which is the one the app loads. The 1936 map predates that data and is checked separately.</summary>
        private static Simulation Modern(ulong seed)
        {
            ProvinceMap map = ProvinceMap.Load(RepoPaths.ModernMapFile);
            // Egypt holds 27 provinces in the 2026 map, so a change in its provinces shows in the treasury
            return Simulation.CreateNew(map, seed, new SimulationConfig(), SimFixture.NationByTag(map, "EGY"));
        }

        [Fact]
        public void The1936MapCarriesNoReligionDataAndSaysSoByStayingQuiet()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 70);
            int withData = 0;
            for (int i = 0; i < simulation.World.Provinces.Length; i++)
                if (ReligionSystem.Total(simulation.World.Provinces[i]) > 0) withData++;
            Assert.Equal(0, withData);
            ReligionSystem.Monthly(simulation);
            for (int i = 0; i < simulation.World.Provinces.Length; i++)
                Assert.Equal(0, simulation.World.Provinces[i].Unrest);
        }
        private static int ProvinceWithFaith(Simulation simulation, int dominant, int minimumShare = 50)
        {
            WorldState world = simulation.World;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                int total = ReligionSystem.Total(province);
                if (total <= 0) continue;
                int top = ReligionSystem.Dominant(province);
                if (top != dominant) continue;
                if (province.Religion[top] * 100 / total >= minimumShare) return i;
            }
            return -1;
        }

        [Fact]
        public void TheProvincesCarryTheRealFaithShares()
        {
            Simulation simulation = Modern(71);
            int withData = 0;
            for (int i = 0; i < simulation.World.Provinces.Length; i++)
                if (ReligionSystem.Total(simulation.World.Provinces[i]) > 0) withData++;
            Assert.True(withData > 1000, "the map's religion data should reach most provinces, found " + withData);
        }

        [Fact]
        public void EveryNationGetsTheFaithMostOfItsPeopleFollow()
        {
            Simulation simulation = Modern(72);
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (world.CountProvincesOf(nation.Id) == 0) continue;
                Assert.InRange(nation.StateReligion, (byte)0, (byte)(ReligionSlot.Count - 1));
            }
            NationState egypt = world.Nation(SimFixture.NationByTag(simulation.Map, "EGY"));
            Assert.Equal(ReligionSlot.Muslim, egypt.StateReligion);
        }

        [Fact]
        public void AProvinceOfAnotherFaithGrowsRestlessAndOneOfTheRulersFaithDoesNot()
        {
            // the shares are country-level in the sources, so every province starts on its own ruler's faith;
            // the pressure appears where it really would, when ground changes hands
            Simulation simulation = Modern(73);
            WorldState world = simulation.World;
            int province = -1;
            for (int i = 0; i < world.Provinces.Length && province < 0; i++)
                if (ReligionSystem.Total(world.Provinces[i]) > 0) province = i;
            Assert.True(province >= 0, "the modern map carries faith shares");
            ProvinceState target = world.Provinces[province];
            int homeFaith = ReligionSystem.Dominant(target);

            NationState foreignRuler = null;
            for (int i = 1; i < world.Nations.Length && foreignRuler == null; i++)
                if (world.Nations[i].StateReligion != homeFaith && !world.Nations[i].IsDefeated)
                    foreignRuler = world.Nations[i];
            Assert.NotNull(foreignRuler);

            int loyal = -1;
            for (int i = 0; i < world.Provinces.Length && loyal < 0; i++)
            {
                ProvinceState other = world.Provinces[i];
                NationState ruler = world.Nation(other.Controller);
                if (i == province || ruler == null || ReligionSystem.Total(other) <= 0) continue;
                if (ReligionSystem.Dominant(other) == ruler.StateReligion) loyal = i;
            }
            Assert.True(loyal >= 0);

            // the same ground, now under a ruler of another faith
            target.Unrest = 10;
            world.Provinces[loyal].Unrest = 10;
            target.Controller = foreignRuler.Id;
            ReligionSystem.Monthly(simulation);

            Assert.True(target.Unrest > 10, "a province of another faith gets more restless");
            Assert.Equal(10, world.Provinces[loyal].Unrest);
        }

        [Fact]
        public void UnrestCostsTheTreasuryMoney()
        {
            Simulation calm = Modern(74);
            Simulation restless = Modern(74);
            NationState calmPlayer = calm.World.Nation(calm.World.PlayerNation);
            NationState restlessPlayer = restless.World.Nation(restless.World.PlayerNation);
            calmPlayer.Treasury = 2000;
            restlessPlayer.Treasury = 2000;
            for (int i = 0; i < restless.World.Provinces.Length; i++)
                if (restless.World.Provinces[i].Controller == restlessPlayer.Id) restless.World.Provinces[i].Unrest = 100;
            int calmBefore = calmPlayer.Treasury;
            int restlessBefore = restlessPlayer.Treasury;

            EconomySystem.Monthly(calm);
            EconomySystem.Monthly(restless);

            Assert.True(restlessPlayer.Treasury - restlessBefore < calmPlayer.Treasury - calmBefore,
                "a country in unrest collects less than a calm one: calm delta " +
                (calmPlayer.Treasury - calmBefore) + ", restless delta " + (restlessPlayer.Treasury - restlessBefore) +
                ", provinces " + calm.World.CountProvincesOf(calmPlayer.Id));
        }

        [Fact]
        public void ReligionComesBackFromTheMapWhenASaveIsLoaded()
        {
            Simulation simulation = Modern(75);
            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);
            int withData = 0;
            for (int i = 0; i < loaded.Provinces.Length; i++)
                if (ReligionSystem.Total(loaded.Provinces[i]) > 0) withData++;
            Assert.True(withData > 1000, "religion is map data and comes back with the map");
            NationState egypt = loaded.Nation(SimFixture.NationByTag(simulation.Map, "EGY"));
            Assert.Equal(ReligionSlot.Muslim, egypt.StateReligion);
        }
    }
}
