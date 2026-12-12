using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M40: the coordinates the move card prints while an army marches come from here, and so does the marker on
    /// the map. A standing army sits on its province centre, a marching one sits part of the way to the next.
    /// </summary>
    public class M40_MarchingPositionTests
    {
        [Fact]
        public void AStandingArmySitsOnItsProvinceCentre()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            Army army = world.ArmiesOf(world.Nations[world.PlayerNation].Id)[0];
            army.MoveTarget = -1;
            army.MoveProgress = 0;

            double lon, lat;
            Assert.True(MovementSystem.PositionOf(simulation, army, out lon, out lat));
            Assert.Equal((double)simulation.Map.Provinces[army.ProvinceId].CenterLon, lon, 4);
            Assert.Equal((double)simulation.Map.Provinces[army.ProvinceId].CenterLat, lat, 4);
        }

        [Fact]
        public void AMarchingArmySitsBetweenItsProvinceAndTheOneItIsEntering()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            int a, b;
            byte owner;
            Assert.True(SimFixtureHelpers.TryFindInternalBorder(SimFixture.Map, world, out a, out b, out owner));
            Army army = world.ArmiesOf(owner)[0];
            army.ProvinceId = a;
            army.MoveTarget = b;
            army.MoveProgress = 50;

            double lon, lat;
            Assert.True(MovementSystem.PositionOf(simulation, army, out lon, out lat));
            double expectLon = (simulation.Map.Provinces[a].CenterLon + simulation.Map.Provinces[b].CenterLon) / 2.0;
            double expectLat = (simulation.Map.Provinces[a].CenterLat + simulation.Map.Provinces[b].CenterLat) / 2.0;
            Assert.Equal(expectLon, lon, 3);
            Assert.Equal(expectLat, lat, 3);

            // the ends of the march are the two centres themselves, so the marker never overshoots the province
            army.MoveProgress = 0;
            MovementSystem.PositionOf(simulation, army, out lon, out lat);
            Assert.Equal((double)simulation.Map.Provinces[a].CenterLon, lon, 3);
            army.MoveProgress = 100;
            MovementSystem.PositionOf(simulation, army, out lon, out lat);
            Assert.Equal((double)simulation.Map.Provinces[b].CenterLon, lon, 3);
        }
    }
}
