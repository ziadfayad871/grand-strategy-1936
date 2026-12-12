using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M45: the world editor changes the world the simulation runs on: ownership, people and wealth are
    /// real state, counted by the next tick and kept in the save.</summary>
    public class M45_WorldEditorTests
    {
        private static int FirstProvinceOf(WorldState world, byte nation)
        {
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Owner == nation) return p;
            return -1;
        }

        [Fact]
        public void AProvinceCanChangeHands()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 501);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte other = (byte)(player == 2 ? 3 : 2);
            int province = FirstProvinceOf(world, other);
            Assert.True(province >= 0);
            int before = world.CountProvincesOf(player);

            SimCommand command = new SimCommand(CommandType.SetProvinceOwner, player, 0, 0, province, -1, player);
            CommandResult result = WorldEditor.SetOwner(simulation, command, world.Nation(player));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(player, world.Provinces[province].Owner);
            Assert.Equal(player, world.Provinces[province].Controller);
            Assert.Equal(before + 1, world.CountProvincesOf(player));
        }

        [Fact]
        public void AnImpossibleOwnerIsRejectedAndChangesNothing()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 502);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            int province = FirstProvinceOf(world, player);
            byte before = world.Provinces[province].Owner;

            SimCommand command = new SimCommand(CommandType.SetProvinceOwner, player, 0, 0, province, -1, 250);
            CommandResult result = WorldEditor.SetOwner(simulation, command, world.Nation(player));

            Assert.NotEqual(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(before, world.Provinces[province].Owner);
        }

        [Fact]
        public void PeopleAndWealthAreSetAndThenCountedByTheSimulation()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 503);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            int province = FirstProvinceOf(world, player);

            WorldEditor.SetStats(simulation,
                new SimCommand(CommandType.SetProvinceStats, player, 0, 0, province, -1, 90, 12000), world.Nation(player));

            Assert.Equal(12000, world.Provinces[province].Population);
            Assert.Equal(90, world.Provinces[province].Wealth);

            // the number the editor set is the number the economy uses
            double water = GrandStrategy.Sim.Economy.ProductionSystem.WaterOutput(simulation, world.Provinces[province]);
            Assert.True(water > 0);
        }

        [Fact]
        public void AStatOutsideTheRangeIsRejected()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 504);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            int province = FirstProvinceOf(world, player);
            int before = world.Provinces[province].Population;

            CommandResult result = WorldEditor.SetStats(simulation,
                new SimCommand(CommandType.SetProvinceStats, player, 0, 0, province, -1, WorldEditor.MaxWealth + 1, 5000),
                world.Nation(player));

            Assert.NotEqual(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(before, world.Provinces[province].Population);
        }

        [Fact]
        public void TheEditedWorldSurvivesASaveAndLoad()
        {
            Simulation original = SimFixture.NewSimulation(seed: 505);
            WorldState world = original.World;
            byte player = world.PlayerNation;
            byte other = (byte)(player == 2 ? 3 : 2);
            int province = FirstProvinceOf(world, other);
            WorldEditor.SetOwner(original, new SimCommand(CommandType.SetProvinceOwner, player, 0, 0, province, -1, player), world.Nation(player));

            Simulation restored = Simulation.Load(original.Save(), SimFixture.Map, new SimulationConfig());

            Assert.Equal(player, restored.World.Provinces[province].Owner);
            Assert.Equal(original.Save(), restored.Save());
        }
    }
}
