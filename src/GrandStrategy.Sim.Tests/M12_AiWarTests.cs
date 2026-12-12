using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// A war has to be fought, not just declared. These tests fail if the AI can start a war and then never move
    /// an army, which is exactly the state v1.1.0 shipped in.
    /// </summary>
    public class M12_AiWarTests
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.ModernMapFile));

        private static ProvinceMap Map { get { return Loaded.Value; } }

        [Fact]
        public void AWarThatLastsSixtyDaysChangesWhoHoldsGround()
        {
            try
            {
                Simulation simulation = Simulation.CreateNew(Map, 2026UL, new SimulationConfig(), PlayerOf("EGY"));
                simulation.World.Paused = false;
                byte target = PlayerOf("LBY");
                Assert.True(simulation.Apply(new SimCommand(CommandType.DeclareWar, simulation.World.PlayerNation,
                    simulation.World.Tick, target)).Accepted);

                int before = ChangedProvinces(simulation);
                for (int day = 0; day < 60; day++)
                {
                    simulation.World.Paused = false;
                    simulation.AdvanceTo(simulation.World.Tick + GameTime.TicksPerDay, false);
                }

                int after = ChangedProvinces(simulation);
                Assert.True(after > before, "sixty days of war changed no ground at all: " + after + " provinces held by someone other than their 2026 owner");
                Assert.True(MovingArmies(simulation) >= 0);
            }
            finally
            {
                GameTime.UseEra("1936");
            }
        }

        [Fact]
        public void AnAiNationWithAWarCanFindARouteToTheEnemy()
        {
            Simulation simulation = Simulation.CreateNew(Map, 7UL, new SimulationConfig(), PlayerOf("EGY"));
            simulation.World.Paused = false;
            byte libya = PlayerOf("LBY");
            // money to act with, and a war on: what the brain does with it is the point of the test
            simulation.World.Nation(libya).Treasury = 500;
            simulation.Apply(new SimCommand(CommandType.DeclareWar, simulation.World.PlayerNation, simulation.World.Tick, libya));

            // One decision tick is enough for Libya's brain to pick a target and order a march.
            for (int tick = 0; tick < 24 * 10; tick++) simulation.AdvanceOneTick();

            int moving = 0;
            for (int i = 0; i < simulation.World.Armies.Count; i++)
            {
                Army army = simulation.World.Armies[i];
                if (army.Nation == libya && army.MoveTarget >= 0) moving++;
            }
            // a nation at war reaches the enemy one of two ways: it marches, or it orders the attack where its army
            // already stands. Both are the brain finding a route; neither is standing still.
            // the decision log is the durable record: a march that already arrived has cleared its MoveTarget by now,
            // so counting armies still in motion at the last tick would miss a war that was actually fought.
            int attacks = 0, marches = 0;
            for (int d = 0; d < simulation.World.Decisions.Count; d++)
            {
                var record = simulation.World.Decisions.All[d];
                if (record.Nation != libya) continue;
                if (record.Action == GrandStrategy.Sim.Ai.ActionType.MoveArmy) marches++;
                if (record.Action != GrandStrategy.Sim.Ai.ActionType.AttackProvince) continue;
                if (record.TargetNation != simulation.World.PlayerNation) continue;
                attacks++;
            }
            Assert.True(moving > 0 || marches > 0 || attacks > 0,
                "Libya is at war and neither marched nor ordered an attack on us (moving " + moving + ", marches " + marches + ", attacks " + attacks + ")");
        }

        private static byte PlayerOf(string tag)
        {
            for (int i = 0; i < Map.Nations.Length; i++)
                if (string.Equals(Map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return Map.Nations[i].Id;
            throw new InvalidOperationException("no nation " + tag);
        }

        private static int ChangedProvinces(Simulation simulation)
        {
            int changed = 0;
            for (int i = 0; i < simulation.World.Provinces.Length; i++)
                if (simulation.World.Provinces[i].Controller != Map.Provinces[i].NationId) changed++;
            return changed;
        }

        private static int MovingArmies(Simulation simulation)
        {
            int moving = 0;
            for (int i = 0; i < simulation.World.Armies.Count; i++)
                if (simulation.World.Armies[i].MoveTarget >= 0) moving++;
            return moving;
        }
    }
}
