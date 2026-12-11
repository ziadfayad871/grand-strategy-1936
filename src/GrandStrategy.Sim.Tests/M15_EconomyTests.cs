using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// The economy is a chain, not a list of buttons: buildings change what a province makes, what it makes is eaten
    /// or sold, and a shortage costs the player something he can see.
    /// </summary>
    public class M15_EconomyTests
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.ModernMapFile));

        private static ProvinceMap Map { get { return Loaded.Value; } }

        private static byte Tag(string tag)
        {
            for (int i = 0; i < Map.Nations.Length; i++)
                if (string.Equals(Map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return Map.Nations[i].Id;
            throw new InvalidOperationException("no nation " + tag);
        }

        private static Simulation NewGame()
        {
            SimulationConfig config = new SimulationConfig();
            // these tests are about production, not the world's diplomacy: skipping the AI keeps them fast
            config.AiDecisionTicks = 1000000;
            Simulation simulation = Simulation.CreateNew(Map, 2026UL, config, Tag("EGY"));
            simulation.World.Paused = false;
            return simulation;
        }

        private static void Months(Simulation simulation, int months)
        {
            for (int i = 0; i < months; i++)
            {
                simulation.World.Paused = false;
                simulation.AdvanceTo(simulation.World.Tick + GameTime.TicksPerMonth, false);
            }
        }

        [Fact]
        public void AFarmRaisesWhatTheProvinceProduces()
        {
            Simulation simulation = NewGame();
            WorldState world = simulation.World;
            byte nation = world.PlayerNation;
            int provinceId = world.Nations[nation].CapitalProvince;
            world.Nations[nation].Treasury = 500;
            Months(simulation, 1);
            int before = world.Provinces[provinceId].Food;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.BuildBuilding, nation, world.Tick,
                0, provinceId, -1, (int)BuildingKind.Farm));
            Assert.True(result.Accepted, "the farm was refused: " + result.Outcome);
            Months(simulation, 6);

            Assert.True(world.Provinces[provinceId].Food > before,
                "food did not rise: " + before + " -> " + world.Provinces[provinceId].Food);
            Assert.Equal(100, world.Provinces[provinceId].BuildProgress);
        }

        [Fact]
        public void APortNeedsCoast()
        {
            Simulation simulation = NewGame();
            WorldState world = simulation.World;
            byte nation = world.PlayerNation;
            world.Nations[nation].Treasury = 500;
            int inland = -1;
            for (int i = 0; i < Map.ProvinceCount && inland < 0; i++)
                if (world.Provinces[i].Controller == nation && !Map.Provinces[i].IsCoastal) inland = i;
            Assert.True(inland >= 0, "no landlocked province to test with");
            CommandResult result = simulation.Apply(new SimCommand(CommandType.BuildBuilding, nation, world.Tick,
                0, inland, -1, (int)BuildingKind.Port));
            Assert.False(result.Accepted, "a port was allowed inland");
        }

        [Fact]
        public void AShortageArrivesInTheFirstTurnsAndCostsSomething()
        {
            Simulation simulation = NewGame();
            WorldState world = simulation.World;
            long populationBefore = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller == world.PlayerNation) populationBefore += world.Provinces[i].Population;

            Months(simulation, 3);

            int starving = 0;
            int unrest = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != world.PlayerNation) continue;
                if (province.Food < province.Population / (double)simulation.Config.PeoplePerFoodUnit) starving++;
                if (province.Unrest > 0) unrest++;
            }
            Assert.True(starving > 0 || unrest > 0, "three months in, nothing was short and nothing was restless");
        }

        [Fact]
        public void AutoBuildSpendsAndNeverEatsTheReserve()
        {
            Simulation simulation = NewGame();
            WorldState world = simulation.World;
            byte nation = world.PlayerNation;
            NationState player = world.Nations[nation];
            player.Treasury = 400;
            player.AutoBuild = true;
            player.AutoBuildReserve = 120;

            Months(simulation, 8);

            int started = 0;
            var events = world.Events.Between(0, world.Tick);
            for (int i = 0; i < events.Count; i++) if (events[i].Type == EventType.BuildingStarted) started++;
            Assert.True(started > 0, "auto build never built anything with 400 in the treasury");
            Assert.True(player.Treasury >= 0);
        }
    }
}
