using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M38: fuel is real state. A march costs it, a dry army stops where it stands instead of teleporting,
    /// ground you hold fills the tank back up, and the number survives a save.
    /// </summary>
    public class M38_FuelTests
    {
        private static int Border(WorldState world, byte nation, out int from)
        {
            int a, b;
            byte owner;
            Assert.True(SimFixtureHelpers.TryFindInternalBorder(SimFixture.Map, world, out a, out b, out owner));
            from = a;
            return b;
        }

        [Fact]
        public void AMarchCostsFuelAndTheTankDrains()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            int from;
            int to = Border(world, 0, out from);
            Army army = world.ArmiesOf(world.Provinces[from].Owner)[0];
            army.ProvinceId = from;
            army.Fuel = Army.FuelCapacity;
            int cost = simulation.Config.FuelPerProvince;

            Assert.True(simulation.Apply(new SimCommand(CommandType.MoveArmy, army.Nation, world.Tick, 0, to, army.Id)).Accepted);
            // exactly the ticks the march takes: one province is BaseMoveTicksPerProvince ticks, and no more, so
            // the refill that starts once the army is standing still does not muddy the reading
            simulation.AdvanceTo(simulation.Config.BaseMoveTicksPerProvince, false);

            Assert.Equal(to, army.ProvinceId);
            Assert.Equal(Army.FuelCapacity - cost, army.Fuel);
        }

        [Fact]
        public void ADryArmyDoesNotMarch()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            int from;
            int to = Border(world, 0, out from);
            Army army = world.ArmiesOf(world.Provinces[from].Owner)[0];
            army.ProvinceId = from;
            army.Fuel = 0;

            simulation.Apply(new SimCommand(CommandType.MoveArmy, army.Nation, world.Tick, 0, to, army.Id));
            simulation.AdvanceTo(40, false);

            Assert.Equal(from, army.ProvinceId);
            Assert.False(army.IsMoving);
        }

        [Fact]
        public void StandingOnYourOwnGroundFillsTheTankBackUp()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            Army army = world.ArmiesOf(world.PlayerNation)[0];
            ProvinceState home = world.Provinces[army.ProvinceId];
            if (home.Controller != army.Nation)
            {
                for (int i = 0; i < world.Provinces.Length; i++)
                {
                    if (world.Provinces[i].Controller != army.Nation) continue;
                    army.ProvinceId = i;
                    break;
                }
            }
            army.MoveTarget = -1;
            army.Fuel = 10;
            int before = army.Fuel;
            for (int t = 0; t < 10; t++) simulation.AdvanceOneTick();
            Assert.True(army.Fuel > before, "an army resting on its own ground did not refuel: " + army.Fuel);
        }

        [Fact]
        public void FuelSurvivesASaveAndLoad()
        {
            Simulation simulation = SimFixture.NewSimulation();
            Army army = simulation.World.ArmiesOf(simulation.World.PlayerNation)[0];
            army.Fuel = 37;
            byte[] bytes = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(bytes, SimFixture.Map);
            Army again = loaded.ArmyById(army.Id);
            Assert.NotNull(again);
            Assert.Equal(37, again.Fuel);
        }
    }
}
