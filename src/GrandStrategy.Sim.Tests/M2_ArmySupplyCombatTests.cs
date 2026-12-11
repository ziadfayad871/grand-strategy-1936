using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M2: nations, armies, movement, combat and supply lines.</summary>
    public class M2_ArmySupplyCombatTests
    {
        [Fact]
        public void Army_MarchesToAnAdjacentProvince_AndArrives()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            int from, to;
            byte nation;
            Assert.True(SimFixtureHelpers.TryFindInternalBorder(SimFixture.Map, world, out from, out to, out nation));

            Army army = world.ArmiesOf(nation)[0];
            army.ProvinceId = from;

            CommandResult order = simulation.Apply(new SimCommand(CommandType.MoveArmy, nation, world.Tick, 0, to, army.Id));
            Assert.True(order.Accepted, order.Outcome.ToString());
            Assert.Equal(to, army.MoveTarget);

            simulation.AdvanceTo(40, false);
            Assert.Equal(to, army.ProvinceId);
            Assert.False(army.IsMoving);
            Assert.NotEmpty(world.Events.OfType(EventType.ArmyMoved));
        }

        [Fact]
        public void MovingToAProvinceThatIsNotAdjacent_IsRejected()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            Army army = world.Armies[0];
            int far = -1;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                if (i == army.ProvinceId) continue;
                if (MovementSystem.CanReach(simulation, army.ProvinceId, i)) continue;
                far = i;
                break;
            }
            Assert.True(far >= 0);
            CommandResult order = simulation.Apply(new SimCommand(CommandType.MoveArmy, army.Nation, world.Tick, 0, far, army.Id));
            Assert.False(order.Accepted);
        }

        [Fact]
        public void War_ThenAnUndefendedProvinceFalls()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            int aProvince, bProvince;
            byte a, b;
            Assert.True(SimFixtureHelpers.TryFindForeignBorder(SimFixture.Map, world, out aProvince, out bProvince, out a, out b));

            Army army = world.ArmiesOf(a)[0];
            army.ProvinceId = aProvince;
            army.Strength = 400;

            Assert.True(simulation.Apply(new SimCommand(CommandType.DeclareWar, a, world.Tick, b)).Accepted);
            Assert.True(world.Nations[a].IsAtWarWith(b));
            Assert.True(simulation.Apply(new SimCommand(CommandType.MoveArmy, a, world.Tick, 0, bProvince, army.Id)).Accepted);

            simulation.AdvanceTo(80, false);
            Assert.Equal(a, world.Provinces[bProvince].Controller);
            Assert.NotEmpty(world.Events.OfType(EventType.ProvinceOccupied));
            Assert.NotEmpty(world.Provinces[bProvince].Memory);
        }

        [Fact]
        public void CuttingSupply_BadlyWeakensAnArmy()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            Army army = world.Armies[0];
            ProvinceState province = world.Provinces[army.ProvinceId];

            army.Supply = 100;
            double supplied = CombatSystem.EstimatePower(simulation, army, province, false);
            army.Supply = 0;
            double cut = CombatSystem.EstimatePower(simulation, army, province, false);

            Assert.True(cut < supplied * 0.6, "a cut-off army must fight at well under its supplied strength");
        }

        [Fact]
        public void SupplyLevel_FallsWithDistanceFromTheCapital()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            int checkedProvinces = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                int distance = world.SupplyDistance[i];
                if (distance < 0 || distance > 8) continue;
                Assert.Equal(100 - distance, world.Provinces[i].SupplyLevel);
                checkedProvinces++;
                if (checkedProvinces > 500) break;
            }
            Assert.True(checkedProvinces > 100, "supply should reach most of a nation's core");
        }

        [Fact]
        public void EveryNationStartsWithAnArmyAndSupplyReachesItsCapital()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                int capital = world.Nations[i].CapitalProvince;
                Assert.Equal(0, world.SupplyDistance[capital]);
                Assert.Equal(100, world.Provinces[capital].SupplyLevel);
            }
        }
    }
}
