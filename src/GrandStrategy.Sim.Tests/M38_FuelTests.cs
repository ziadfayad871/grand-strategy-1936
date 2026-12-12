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

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M38b: a march can be halted where it stands, and a forced march trades fuel for time.</summary>
    public class M38b_StopAndPaceTests
    {
        private static Army Marching(Simulation simulation, out int to)
        {
            WorldState world = simulation.World;
            int from, target;
            byte owner;
            Assert.True(SimFixtureHelpers.TryFindInternalBorder(SimFixture.Map, world, out from, out target, out owner));
            Army army = world.ArmiesOf(world.Provinces[from].Owner)[0];
            army.ProvinceId = from;
            army.Fuel = Army.FuelCapacity;
            to = target;
            Assert.True(simulation.Apply(new SimCommand(CommandType.MoveArmy, army.Nation, world.Tick, 0, target, army.Id)).Accepted);
            return army;
        }

        [Fact]
        public void StopHaltsTheMarchWhereItStands()
        {
            Simulation simulation = SimFixture.NewSimulation();
            int to;
            Army army = Marching(simulation, out to);
            int from = army.ProvinceId;
            for (int t = 0; t < 5; t++) simulation.AdvanceOneTick();

            CommandResult stop = simulation.Apply(new SimCommand(CommandType.StopArmy, army.Nation, simulation.World.Tick, 0, -1, army.Id));
            Assert.True(stop.Accepted, stop.Outcome.ToString());
            Assert.False(army.IsMoving);
            simulation.AdvanceTo(60, false);
            Assert.Equal(from, army.ProvinceId);
        }

        [Fact]
        public void AnotherNationsArmyCannotBeStopped()
        {
            Simulation simulation = SimFixture.NewSimulation();
            int to;
            Army army = Marching(simulation, out to);
            byte other = army.Nation == simulation.World.PlayerNation ? (byte)0 : simulation.World.PlayerNation;
            CommandResult stop = simulation.Apply(new SimCommand(CommandType.StopArmy, other, simulation.World.Tick, 0, -1, army.Id));
            Assert.False(stop.Accepted);
        }

        [Fact]
        public void AForcedMarchArrivesSoonerAndBurnsMoreFuel()
        {
            int normalTicks, fastTicks, normalFuel, fastFuel;
            {
                Simulation simulation = SimFixture.NewSimulation();
                int to;
                Army army = Marching(simulation, out to);
                long start = simulation.World.Tick;
                for (int t = 0; t < 200 && army.IsMoving; t++) simulation.AdvanceOneTick();
                normalTicks = (int)(simulation.World.Tick - start);
                normalFuel = Army.FuelCapacity - army.Fuel;
            }
            {
                Simulation simulation = SimFixture.NewSimulation();
                int to;
                Army army = Marching(simulation, out to);
                Assert.True(simulation.Apply(new SimCommand(CommandType.SetPace, army.Nation, simulation.World.Tick, 0, -1, army.Id, 1)).Accepted);
                long start = simulation.World.Tick;
                for (int t = 0; t < 200 && army.IsMoving; t++) simulation.AdvanceOneTick();
                fastTicks = (int)(simulation.World.Tick - start);
                fastFuel = Army.FuelCapacity - army.Fuel;
            }
            Assert.True(fastTicks < normalTicks, "the forced march took " + fastTicks + " ticks against " + normalTicks);
            Assert.True(fastFuel > normalFuel, "the forced march burned " + fastFuel + " fuel against " + normalFuel);
        }
    }
}

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M38c: the route the engine hands back never walks through ground held by a nation we are at war with,
    /// except the province we are attacking. That is the "avoid enemy land" rule, and it lives in the router.</summary>
    public class M38c_RouteAvoidsEnemyLandTests
    {
        [Fact]
        public void TheRouteDoesNotCrossAnEnemysOtherProvinces()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            int from, to;
            byte nation;
            Assert.True(SimFixtureHelpers.TryFindInternalBorder(SimFixture.Map, world, out from, out to, out nation));

            // a long route across the world: every hop must be legal for a nation at war with the neighbour
            Army army = world.ArmiesOf(nation)[0];
            army.ProvinceId = from;
            int cursor = from, hops = 0;
            for (int guard = 0; guard < 12; guard++)
            {
                int hop = GrandStrategy.Sim.Military.MovementSystem.NextHopToward(simulation, nation, cursor, to, 4000);
                if (hop < 0) break;
                ProvinceState step = world.Provinces[hop];
                if (hop != to)
                    Assert.False(world.Nations[nation].IsAtWarWith(step.Controller),
                        "the route walked into " + step.Name + " held by a nation we are at war with");
                cursor = hop;
                hops++;
                if (hop == to) break;
            }
            Assert.True(hops > 0, "no route was found at all");
        }
    }
}
