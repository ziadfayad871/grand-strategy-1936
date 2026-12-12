using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Politics;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>A national focus is a promise paid for in months: one at a time, a path in order, and the country
    /// gets what the focus said when it lands.</summary>
    public class M16_FocusTests
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.ModernMapFile));

        private static ProvinceMap Map { get { return Loaded.Value; } }

        private static Simulation Start()
        {
            Simulation simulation = Simulation.CreateNew(Map, 2026UL, new SimulationConfig(), Tag("EGY"));
            simulation.World.Paused = false;
            return simulation;
        }

        private static byte Tag(string tag)
        {
            for (int i = 0; i < Map.Nations.Length; i++)
                if (string.Equals(Map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return Map.Nations[i].Id;
            throw new InvalidOperationException("no nation " + tag);
        }

        [Fact]
        public void AFocusPaysWhenItLandsAndOnlyOneRunsAtATime()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int before = player.Treasury;

            CommandResult started = simulation.Apply(new SimCommand(CommandType.StartFocus, player.Id, world.Tick, 0, -1, -1, 0, 1));
            Assert.True(started.Accepted);
            Assert.Equal(1, player.FocusId);

            // a second focus is refused while the first is running
            CommandResult second = simulation.Apply(new SimCommand(CommandType.StartFocus, player.Id, world.Tick, 0, -1, -1, 0, 4));
            Assert.False(second.Accepted);

            Focus focus = FocusTree.ById(1);
            for (int month = 0; month < focus.Months; month++) FocusSystem.Monthly(simulation);

            Assert.True(FocusSystem.IsDone(player, 1));
            Assert.Equal(0, player.FocusId);
            Assert.Equal(before + focus.Treasury, player.Treasury);
        }

        [Fact]
        public void APathIsWalkedInOrder()
        {
            Simulation simulation = Start();
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            // the second industrial focus needs the first one finished
            CommandResult early = simulation.Apply(new SimCommand(CommandType.StartFocus, player.Id, simulation.World.Tick, 0, -1, -1, 0, 2));
            Assert.False(early.Accepted);

            simulation.Apply(new SimCommand(CommandType.StartFocus, player.Id, simulation.World.Tick, 0, -1, -1, 0, 1));
            for (int month = 0; month < 3; month++) FocusSystem.Monthly(simulation);
            CommandResult after = simulation.Apply(new SimCommand(CommandType.StartFocus, player.Id, simulation.World.Tick, 0, -1, -1, 0, 2));
            Assert.True(after.Accepted);
        }

        [Fact]
        public void AMilitaryFocusTouchesTheArmiesOnTheMap()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int before = player.Manpower;
            simulation.Apply(new SimCommand(CommandType.StartFocus, player.Id, world.Tick, 0, -1, -1, 0, 4));
            for (int month = 0; month < 3; month++) FocusSystem.Monthly(simulation);
            Assert.Equal(before + FocusTree.ById(4).Manpower, player.Manpower);
        }

        [Fact]
        public void AFocusSurvivesASaveAndLoad()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            simulation.Apply(new SimCommand(CommandType.StartFocus, player.Id, world.Tick, 0, -1, -1, 0, 7));
            FocusSystem.Monthly(simulation);

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, Map);
            NationState reloaded = loaded.Nation(world.PlayerNation);
            Assert.Equal(7, reloaded.FocusId);
            Assert.Equal(player.FocusProgress, reloaded.FocusProgress);
            Assert.Equal(player.FocusesDone, reloaded.FocusesDone);
        }
    }
}
