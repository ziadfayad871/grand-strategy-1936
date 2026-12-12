using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M41: the options on the move card are orders, not decorations. A stance changes what an army is worth in a
    /// fight and where it can refuel, and turning the roads off really makes the march slower.
    /// </summary>
    public class M41_StanceAndRoadsTests
    {
        [Fact]
        public void AStanceChangesWhatAnArmyIsWorthInAFight()
        {
            // defensive holds, aggressive pushes, foraging and retreating give ground away
            Assert.True(StanceSystem.PowerMultiplier(ArmyStance.Defensive, true) > 1.0);
            Assert.True(StanceSystem.PowerMultiplier(ArmyStance.Defensive, false) < 1.0);
            Assert.True(StanceSystem.PowerMultiplier(ArmyStance.Aggressive, false) > 1.0);
            Assert.True(StanceSystem.PowerMultiplier(ArmyStance.Aggressive, true) < 1.0);
            Assert.Equal(0.90, StanceSystem.PowerMultiplier(ArmyStance.Foraging, true), 3);
            Assert.Equal(0.90, StanceSystem.PowerMultiplier(ArmyStance.Foraging, false), 3);
        }

        [Fact]
        public void AForagingArmyRefuelsOffItsOwnGroundAndOthersDoNot()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            Army army = world.ArmiesOf(world.Nations[world.PlayerNation].Id)[0];
            // somewhere the army's nation does not control, standing still and nearly dry
            int foreign = -1;
            for (int i = 0; i < world.Provinces.Length && foreign < 0; i++)
                if (world.Provinces[i].Controller != army.Nation && world.Provinces[i].Controller != 0) foreign = i;
            Assert.True(foreign >= 0);
            army.ProvinceId = foreign;
            army.MoveTarget = -1;
            army.MoveProgress = 0;
            army.Fuel = 10;
            army.Stance = ArmyStance.Defensive;
            simulation.AdvanceTo(world.Tick + 1, false);
            Assert.Equal(10, army.Fuel);

            army.Stance = ArmyStance.Foraging;
            simulation.AdvanceTo(world.Tick + 1, false);
            Assert.True(army.Fuel > 10);
        }

        [Fact]
        public void RoadsCanBeTurnedOffAndTheFlagSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            Army army = world.ArmiesOf(world.Nations[world.PlayerNation].Id)[0];
            Assert.True(army.UseRoads);

            Assert.True(simulation.Apply(new SimCommand(CommandType.SetRoads, army.Nation, world.Tick, 0, -1, army.Id, 0)).Accepted);
            Assert.False(army.UseRoads);

            byte[] saved = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(saved, SimFixture.Map);
            Army again = loaded.ArmyById(army.Id);
            Assert.NotNull(again);
            Assert.False(again.UseRoads);
        }
    }
}
