using System.Linq;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    public class M45_FrontAndTimelineTests
    {
        [Fact]
        public void BorderPlannerDistributesTwoUnitsAndRestoresItsAssignmentsFromSave()
        {
            var sim = SimFixture.NewSimulation();
            int a = -1, b = -1;
            byte actor = 0;
            foreach (ProvinceState p in sim.World.Provinces)
            {
                if (p.Controller == 0 || !FrontSystem.IsBorder(sim, p.Controller, p.Id)) continue;
                foreach (int n in sim.Map.Neighbors(p.Id))
                    if (FrontSystem.IsBorder(sim, p.Controller, n)) { a = p.Id; b = n; actor = p.Controller; break; }
                if (a >= 0) break;
            }
            Assert.True(a >= 0 && b >= 0);
            sim.World.PlayerNation = actor;
            sim.World.Armies.Clear();
            NationState nation = sim.World.Nation(actor);
            nation.ArmyIds.Clear();
            for (int i = 1; i <= 2; i++)
            {
                sim.World.Armies.Add(new Army { Id = i, Nation = actor, ProvinceId = a, MoveTarget = -1, Strength = 20, Fuel = Army.FuelCapacity });
                nation.ArmyIds.Add(i);
            }
            Assert.False(sim.Apply(new SimCommand(CommandType.ActivateFront, actor, 0)).Accepted);
            Assert.True(sim.Apply(new SimCommand(CommandType.AddFrontTile, actor, 0, provinceId: a)).Accepted);
            Assert.False(sim.Apply(new SimCommand(CommandType.AddFrontTile, actor, 0, provinceId: a)).Accepted);
            Assert.True(sim.Apply(new SimCommand(CommandType.AddFrontTile, actor, 0, provinceId: b)).Accepted);
            Assert.True(sim.Apply(new SimCommand(CommandType.ActivateFront, actor, 0)).Accepted);
            Assert.Equal(b, sim.World.Armies[1].MoveTarget);
            var loaded = Simulation.Load(sim.Save(), sim.Map, sim.Config);
            var again = loaded.World.Nation(actor);
            Assert.True(again.FrontActive);
            Assert.Equal(new[] { a, b }, again.FrontTiles.ToArray());
            Assert.Equal(b, loaded.World.Armies[1].FrontTile);
            for (int i = 0; i < 500 && loaded.World.Armies[1].IsMoving; i++) MovementSystem.Tick(loaded);
            Assert.Equal(2, FrontSystem.Covered(loaded.World, again));
        }

        [Fact]
        public void TimelinePaginatesWithoutLeakingPrivateDecisionsOrDroppingEvents()
        {
            var sim = SimFixture.NewSimulation();
            byte player = sim.World.PlayerNation;
            for (int i = 1; i <= 6; i++) sim.World.Events.Append(SimEvent.Simple(i, EventType.WarDeclared, player));
            sim.World.Events.Append(new SimEvent(7, EventType.CampaignDecision, player, 0, -1, -1,
                (int)CommandType.SetTaxRate, -1, Visibility.For(player)));
            sim.World.Events.Append(SimEvent.Simple(8, EventType.TradePactSigned, player));
            var loaded = Simulation.Load(sim.Save(), sim.Map, sim.Config);
            var first = CampaignTimeline.Page(loaded.World, player, 1, -1, out int next);
            var last = CampaignTimeline.Page(loaded.World, player, 1, next, out int end);
            Assert.Equal(new long[] { 6, 5, 4, 3 }, first.Select(e => e.Tick));
            Assert.Equal(new long[] { 2, 1 }, last.Select(e => e.Tick));
            Assert.Equal(-1, end);
            Assert.Single(CampaignTimeline.Page(loaded.World, player, 2, -1, out _));
            Assert.Single(CampaignTimeline.Page(loaded.World, player, 3, -1, out _));
            Assert.Empty(CampaignTimeline.Page(loaded.World, 0, 3, -1, out _));
        }
    }
}
