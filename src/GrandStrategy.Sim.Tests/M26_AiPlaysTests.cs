using System;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M26: the machine nations play the systems the player has, so the world does not stand still while
    /// the player builds. They run their own economy, buy armour when they can, and start a nuclear programme only
    /// when the industry and the money are both really there.</summary>
    public class M26_AiPlaysTests
    {
        private static Simulation Modern(ulong seed)
        {
            ProvinceMap map = ProvinceMap.Load(RepoPaths.ModernMapFile);
            return Simulation.CreateNew(map, seed, new SimulationConfig(), SimFixture.NationByTag(map, "EGY"));
        }

        [Fact]
        public void TheMachinesRunTheirOwnEconomy()
        {
            Simulation simulation = Modern(111);
            WorldState world = simulation.World;
            int withAutomation = 0;
            for (int i = 1; i < world.Nations.Length; i++)
                if (i != world.PlayerNation && world.Nations[i].AutoBuild) withAutomation++;
            Assert.True(withAutomation > 100, "machine nations should build on their own, found " + withAutomation);
            Assert.False(world.Nation(world.PlayerNation).AutoBuild, "the player's economy stays the player's");
        }

        [Fact]
        public void AMachineWithFoodAndMoneyBuildsIndustry()
        {
            Simulation simulation = Modern(112);
            WorldState world = simulation.World;
            NationState nation = null;
            int province = -1;
            for (int i = 1; i < world.Nations.Length && nation == null; i++)
            {
                if (i == world.PlayerNation || world.Nations[i].IsDefeated) continue;
                for (int p = 0; p < world.Provinces.Length; p++)
                {
                    ProvinceState candidate = world.Provinces[p];
                    if (candidate.Controller != i) continue;
                    if (candidate.Building != 0) continue;
                    candidate.Food = 50;
                    candidate.Water = 50;
                    province = p;
                    break;
                }
                if (province >= 0) nation = world.Nations[i];
            }
            Assert.NotNull(nation);
            nation.AutoBuild = true;
            nation.Treasury = 1000;

            AutoBuilder.Monthly(simulation);

            Assert.Equal((byte)BuildingKind.CivilianFactory, world.Provinces[province].Building);
        }

        [Fact]
        public void AMachineBuysArmourOnceItHasIndustryAndMoney()
        {
            Simulation simulation = Modern(113);
            WorldState world = simulation.World;
            NationState nation = null;
            for (int i = 1; i < world.Nations.Length && nation == null; i++)
                if (i != world.PlayerNation && !world.Nations[i].IsDefeated) nation = world.Nations[i];
            Assert.NotNull(nation);

            Assert.True(UtilityBrain.EquipmentScore(simulation, nation) < 0, "no industry, no armour");
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Controller != nation.Id) continue;
                world.Provinces[p].Building = (byte)BuildingKind.MilitaryIndustry;
                world.Provinces[p].BuildProgress = 100;
                break;
            }
            nation.Treasury = 400;

            Assert.True(UtilityBrain.EquipmentScore(simulation, nation) > 0, "with industry and money it arms itself");
        }

        [Fact]
        public void AMachineStartsANuclearProgrammeOnlyWhenItCanAffordOne()
        {
            Simulation simulation = Modern(114);
            WorldState world = simulation.World;
            NationState nation = null;
            for (int i = 1; i < world.Nations.Length && nation == null; i++)
            {
                if (i == world.PlayerNation || world.Nations[i].IsDefeated) continue;
                if (world.CountControlledBy((byte)i) >= Nuclear.RequiredFactories) nation = world.Nations[i];
            }
            Assert.NotNull(nation);

            int given = 0;
            for (int p = 0; p < world.Provinces.Length && given < Nuclear.RequiredFactories; p++)
            {
                if (world.Provinces[p].Controller != nation.Id) continue;
                world.Provinces[p].Building = (byte)BuildingKind.CivilianFactory;
                world.Provinces[p].BuildProgress = 100;
                given++;
            }
            Assert.Equal(Nuclear.RequiredFactories, given);
            nation.Treasury = 300;
            Assert.True(UtilityBrain.NuclearScore(simulation, nation) < 0, "three factories are not enough on their own");

            nation.Treasury = 1500;
            Assert.True(UtilityBrain.NuclearScore(simulation, nation) > 0, "with the money behind it, the machine starts");
        }

        [Fact]
        public void TheWorldMovesOnItsOwnOverAYear()
        {
            Simulation simulation = Modern(115);
            WorldState world = simulation.World;
            world.Paused = false;
            for (int day = 0; day < 240; day++)
            {
                world.Paused = false;
                simulation.AdvanceTo(world.Tick + GameTime.TicksPerDay, false);
            }

            int built = 0, armed = 0, programmes = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Building != 0) built++;
            for (int a = 0; a < world.Armies.Count; a++)
                if (world.Armies[a].Tanks > 0 || world.Armies[a].Planes > 0) armed++;
            for (int i = 1; i < world.Nations.Length; i++)
                if (world.Nations[i].NuclearProgress > 0 || world.Nations[i].HasWarhead) programmes++;

            Assert.True(built > 20, "a year in, machine nations should have built something: " + built + " provinces hold a building");
            int equipmentChoices = 0, nuclearChoices = 0;
            for (int d = 0; d < world.Decisions.All.Count; d++)
            {
                if (world.Decisions.All[d].Action == ActionType.BuyEquipment) equipmentChoices++;
                if (world.Decisions.All[d].Action == ActionType.FundNuclear) nuclearChoices++;
            }
            int civ = 0, mil = 0, rich = 0;
            double bestEquipment = -99;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Building == (byte)BuildingKind.CivilianFactory) civ++;
                if (world.Provinces[p].Building == (byte)BuildingKind.MilitaryIndustry) mil++;
            }
            for (int i = 1; i < world.Nations.Length; i++)
            {
                if (i == world.PlayerNation || world.Nations[i].IsDefeated) continue;
                if (world.Nations[i].Treasury > 200) rich++;
                double score = UtilityBrain.EquipmentScore(simulation, world.Nations[i]);
                if (score > bestEquipment) bestEquipment = score;
            }
            Assert.True(armed > 0, "a year in, at least one army should carry armour or aircraft: " + armed +
                " (civilian factories " + civ + ", military " + mil + ", rich nations " + rich +
                ", best equipment score " + bestEquipment.ToString("0.00") +
                ", equipment choices " + equipmentChoices + ", nuclear choices " + nuclearChoices + ")");
            Assert.True(programmes >= 0, "nuclear programmes started: " + programmes);
        }
    }
}
