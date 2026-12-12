using System;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// A waterway is leverage, not decoration: the nation holding the province that commands it is paid, a war or an
    /// occupation closes it, and a closed waterway earns nobody anything while costing every trader something.
    /// </summary>
    public class M16_ChokepointsTests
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
        public void TheSuezCanalIsResolvedToEgyptsOwnProvince()
        {
            int[] ids = Chokepoints.Resolve(Map);
            Assert.Equal(Chokepoints.All.Length, ids.Length);
            int suez = ids[0];
            Assert.True(suez >= 0, "Suez did not resolve to a province");
            Simulation simulation = NewGame();
            Assert.Equal(Tag("EGY"), simulation.World.Provinces[suez].Owner);
        }

        [Fact]
        public void TheHolderIsPaidWhileTheWaterwayIsOpenAndWarStopsIt()
        {
            Simulation simulation = NewGame();
            byte egypt = Tag("EGY");
            int[] ids = Chokepoints.Resolve(Map);

            Months(simulation, 1);
            NationState player = simulation.World.Nation(egypt);
            int paid = player.TradeIncome;
            Assert.True(paid > 0, "the holder of an open Suez was paid nothing");

            Chokepoints.Status open = Chokepoints.Snapshot(simulation, ids)[0];
            Assert.True(open.Open);
            Assert.Equal(paid, open.Income);

            // a war closes it: nobody gets through, including the holder
            player.AtWarWith.Add(Tag("LBY"));
            Months(simulation, 1);
            Chokepoints.Status closed = Chokepoints.Snapshot(simulation, ids)[0];
            Assert.False(closed.Open);
            Assert.Equal(0, closed.Income);
            Assert.True(player.TradeIncome <= 0, "war still paid the holder for the canal");
        }

        [Fact]
        public void AClosedWaterwayCostsTheTradersSomething()
        {
            Simulation simulation = NewGame();
            int[] ids = Chokepoints.Resolve(Map);
            int suez = ids[0];

            // one month of production first, so there is trade to hurt
            Months(simulation, 1);

            // occupy the canal: the sovereign no longer stands on its own ground, so nothing passes
            ProvinceState province = simulation.World.Provinces[suez];
            byte occupier = Tag("LBY");
            province.Controller = occupier;

            NationState trader = null;
            for (int i = 1; i < simulation.World.Nations.Length; i++)
            {
                NationState candidate = simulation.World.Nations[i];
                if (candidate.Id == Tag("EGY") || candidate.Id == occupier) continue;
                if (candidate.Goods > 0) { trader = candidate; break; }
            }
            Assert.NotNull(trader);


            Months(simulation, 1);

            Chokepoints.Status status = Chokepoints.Snapshot(simulation, ids)[0];
            Assert.False(status.Open);
            Assert.Equal(0, status.Income);
            Assert.True(trader.TradeIncome < 0, "a closed canal cost the traders nothing");
            Assert.Equal(occupier, province.Controller);
            Assert.Equal(GameTime.DaysPerMonth * GrandStrategy.Sim.Military.OccupationResistance.DailyRise, province.Resistance);
            Assert.Equal(-1, trader.TradeIncome); // monthly tax or other income can still raise the total treasury
        }
    }
}
