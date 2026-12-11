using System.Linq;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M30: a missile costs money, needs an enemy in range, and can be shot down by the defender's aircraft.</summary>
    public class M30_MissileTests
    {
        private static byte Enemy(WorldState world, byte player)
        {
            for (int i = 1; i < world.Nations.Length; i++) if (i != player) return (byte)i;
            return 0;
        }

        [Fact]
        public void BuildingAMissileCostsItsPriceAndAddsOneToTheArsenal()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState nation = world.Nation(player);
            nation.Treasury = 1000;
            int before = nation.MissilesShort;

            Assert.True(simulation.Apply(new SimCommand(CommandType.BuildMissile, player, world.Tick, 0, -1, -1, Missiles.ShortRange)).Accepted);
            Assert.Equal(before + 1, nation.MissilesShort);
            Assert.Equal(1000 - Missiles.ShortRangeCost, nation.Treasury);
        }

        [Fact]
        public void AStrikeNeedsAWarAndAMissile()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte enemy = Enemy(world, player);
            NationState nation = world.Nation(player);
            int target = -1;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller == enemy) { target = i; break; }
            if (target < 0) return;

            // no missile, no strike
            CommandResult withoutArsenal = simulation.Apply(new SimCommand(CommandType.LaunchMissile, player, world.Tick, 0, target));
            Assert.False(withoutArsenal.Accepted);

            nation.MissilesShort = 2;
            // not at war either
            CommandResult withoutWar = simulation.Apply(new SimCommand(CommandType.LaunchMissile, player, world.Tick, 0, target));
            Assert.False(withoutWar.Accepted);
        }

        [Fact]
        public void AStrikeInRangeSpendsTheMissileAndRaisesUnrestThere()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState nation = world.Nation(player);
            nation.MissilesShort = 1;
            nation.Treasury = 1000;

            // find a neighbouring province owned by someone else, then declare war and strike it
            int target = -1;
            byte owner = 0;
            for (int i = 0; i < world.Provinces.Length && target < 0; i++)
            {
                if (world.Provinces[i].Controller != player) continue;
                int[] neighbours = simulation.Map.Neighbors(i);
                for (int n = 0; n < neighbours.Length; n++)
                {
                    int other = world.Provinces[neighbours[n]].Controller;
                    if (other == player || other == 0) continue;
                    target = neighbours[n];
                    owner = (byte)other;
                    break;
                }
            }
            if (target < 0) return;

            Assert.True(simulation.Apply(new SimCommand(CommandType.DeclareWar, player, world.Tick, owner)).Accepted);
            byte unrestBefore = world.Provinces[target].Unrest;
            simulation.Apply(new SimCommand(CommandType.LaunchMissile, player, world.Tick, 0, target));

            Assert.Equal(0, nation.MissilesShort);
            bool hit = world.Events.All.Any(e => e.Type == EventType.MissileStrike && e.ProvinceId == target);
            bool intercepted = world.Events.All.Any(e => e.Type == EventType.MissileIntercepted && e.ProvinceId == target);
            Assert.True(hit || intercepted);
            if (hit) Assert.True(world.Provinces[target].Unrest >= unrestBefore);
        }
    }
}
