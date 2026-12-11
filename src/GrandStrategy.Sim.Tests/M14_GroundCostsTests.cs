using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// Ground has to cost something: a province defends itself with local resistance, so a march into it forces a
    /// fight and never flips the flag for free.
    /// </summary>
    public class M14_GroundCostsTests
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.ModernMapFile));

        private static ProvinceMap Map { get { return Loaded.Value; } }

        private static byte Tag(string tag)
        {
            for (int i = 0; i < Map.Nations.Length; i++)
                if (string.Equals(Map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return Map.Nations[i].Id;
            throw new InvalidOperationException("no nation " + tag);
        }

        [Fact]
        public void SixtyDaysOfWarProduceBattlesAndNoProvinceWalksOver()
        {
            Simulation simulation = Simulation.CreateNew(Map, 2026UL, new SimulationConfig(), Tag("EGY"));
            simulation.World.Paused = false;
            simulation.Apply(new SimCommand(CommandType.DeclareWar, simulation.World.PlayerNation,
                simulation.World.Tick, Tag("LBY")));
            for (int day = 0; day < 60; day++)
            {
                simulation.World.Paused = false;
                simulation.AdvanceTo(simulation.World.Tick + GameTime.TicksPerDay, false);
            }

            List<SimEvent> events = simulation.World.Events.Between(0, simulation.World.Tick);
            List<SimEvent> battles = new List<SimEvent>();
            List<SimEvent> occupations = new List<SimEvent>();
            for (int i = 0; i < events.Count; i++)
            {
                if (events[i].Type == EventType.BattleFought) battles.Add(events[i]);
                if (events[i].Type == EventType.ProvinceOccupied) occupations.Add(events[i]);
            }

            Assert.True(battles.Count > 0, "sixty days of war produced no battle at all");

            // every province that changed hands was fought over first
            for (int i = 0; i < occupations.Count; i++)
            {
                SimEvent occupation = occupations[i];
                bool fought = false;
                for (int b = 0; b < battles.Count && !fought; b++)
                    if (battles[b].ProvinceId == occupation.ProvinceId && battles[b].Tick <= occupation.Tick) fought = true;
                Assert.True(fought, "province " + occupation.ProvinceId + " changed hands with no fight over it");
            }
        }
    }
}
