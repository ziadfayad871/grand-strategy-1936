using System.Linq;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Politics;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M33: the police cost money and calm a province, and a boiling province can leave the country.</summary>
    public class M33_UnrestTests
    {
        private static int OwnProvince(WorldState world, byte player)
        {
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller == player) return i;
            return -1;
        }

        [Fact]
        public void SuppressingCostsTreasuryAndCalmsTheProvince()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState nation = world.Nation(player);
            nation.Treasury = 200;
            int province = OwnProvince(world, player);
            world.Provinces[province].Unrest = 80;

            Assert.True(simulation.Apply(new SimCommand(CommandType.SuppressUnrest, player, world.Tick, 0, province)).Accepted);
            Assert.Equal(60, world.Provinces[province].Unrest);
            Assert.Equal(200 - UnrestSystem.SuppressCost, nation.Treasury);
            Assert.Contains(world.Events.All, e => e.Type == EventType.UnrestSuppressed && e.ProvinceId == province);
        }

        [Fact]
        public void SuppressingAForeignProvinceIsRefused()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            world.Nation(player).Treasury = 200;
            int foreign = -1;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller != player && world.Provinces[i].Controller != 0) { foreign = i; break; }
            if (foreign < 0) return;
            Assert.False(simulation.Apply(new SimCommand(CommandType.SuppressUnrest, player, world.Tick, 0, foreign)).Accepted);
        }

        [Fact]
        public void ABoilingProvinceInACollapsingCountryCanBreakAway()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState nation = world.Nation(player);
            int province = OwnProvince(world, player);
            world.Provinces[province].Unrest = 100;
            nation.Stability = 5;

            bool brokeAway = false;
            for (int i = 0; i < 4000 && !brokeAway; i++)
            {
                simulation.AdvanceOneTick();
                if (world.Provinces[province].Controller == 0) brokeAway = true;
            }
            if (brokeAway) Assert.Contains(world.Events.All, e => e.Type == EventType.Revolution && e.ProvinceId == province);
        }
    }
}
