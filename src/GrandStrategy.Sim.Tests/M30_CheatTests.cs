using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M30: the console exists only in a world started with it, and each cheat does exactly one thing.</summary>
    public class M30_CheatTests
    {
        private static Simulation World(ulong seed, bool cheats)
        {
            Simulation simulation = SimFixture.NewSimulation(seed: seed);
            simulation.World.CheatsEnabled = cheats;
            return simulation;
        }

        [Fact]
        public void AWorldStartedWithoutCheatsRefusesEveryCheat()
        {
            Simulation simulation = World(151, false);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            int before = player.Treasury;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.ApplyCheat, player.Id,
                simulation.World.Tick, 0, -1, -1, Cheats.Money, 500));

            Assert.Equal(CommandOutcome.RejectedNotAllowed, result.Outcome);
            Assert.Equal(before, player.Treasury);
        }

        [Fact]
        public void TheAmountHeTypesIsTheAmountThatLands()
        {
            Simulation simulation = World(152, true);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            player.Treasury = 10;

            Assert.Equal(CommandOutcome.Accepted, simulation.Apply(new SimCommand(CommandType.ApplyCheat,
                player.Id, simulation.World.Tick, 0, -1, -1, Cheats.Money, 3750)).Outcome);

            Assert.Equal(3760, player.Treasury);
        }

        [Fact]
        public void AnAmountThatWouldDoNothingOrOverflowIsRefused()
        {
            Simulation simulation = World(158, true);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            player.Treasury = 10;
            player.Manpower = 10;

            Assert.Equal(CommandOutcome.RejectedInvalidTarget, simulation.Apply(new SimCommand(CommandType.ApplyCheat,
                player.Id, simulation.World.Tick, 0, -1, -1, Cheats.Money, 0)).Outcome);
            Assert.Equal(CommandOutcome.RejectedInvalidTarget, simulation.Apply(new SimCommand(CommandType.ApplyCheat,
                player.Id, simulation.World.Tick, 0, -1, -1, Cheats.Money, Cheats.MaxMoney + 1)).Outcome);
            Assert.Equal(CommandOutcome.RejectedInvalidTarget, simulation.Apply(new SimCommand(CommandType.ApplyCheat,
                player.Id, simulation.World.Tick, 0, -1, -1, Cheats.Manpower, -5)).Outcome);

            Assert.Equal(10, player.Treasury);
            Assert.Equal(10, player.Manpower);
        }

        [Fact]
        public void ManpowerAndStabilityFollowTheSameRule()
        {
            Simulation simulation = World(153, true);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            player.Manpower = 5;
            player.Stability = 20;

            // the console takes men now: 250000 men is 250 in the thousands manpower is kept in
            simulation.Apply(new SimCommand(CommandType.ApplyCheat, player.Id, simulation.World.Tick, 0, -1, -1, Cheats.Manpower, 250000));
            simulation.Apply(new SimCommand(CommandType.ApplyCheat, player.Id, simulation.World.Tick, 0, -1, -1, Cheats.Stability, 55));

            Assert.Equal(255, player.Manpower);
            Assert.Equal(55, player.Stability);
        }

        [Fact]
        public void FinishingBuildsTouchesOnlyYourOwnProvinces()
        {
            Simulation simulation = World(154, true);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int mine = -1, theirs = -1;
            for (int i = 0; i < world.Provinces.Length && (mine < 0 || theirs < 0); i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller == player.Id && mine < 0) { province.Building = (byte)GrandStrategy.Sim.Economy.BuildingKind.Farm; province.BuildProgress = 10; mine = i; }
                else if (province.Controller != player.Id && theirs < 0) { province.Building = (byte)GrandStrategy.Sim.Economy.BuildingKind.Farm; province.BuildProgress = 10; theirs = i; }
            }
            Assert.True(mine >= 0 && theirs >= 0);

            simulation.Apply(new SimCommand(CommandType.ApplyCheat, player.Id, world.Tick, 0, -1, -1, Cheats.FinishBuilds, 1));

            Assert.Equal(100, world.Provinces[mine].BuildProgress);
            Assert.Equal(10, world.Provinces[theirs].BuildProgress);
        }

        [Fact]
        public void AnUnknownCheatIsRefused()
        {
            Simulation simulation = World(155, true);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            Assert.Equal(CommandOutcome.RejectedInvalidTarget, simulation.Apply(new SimCommand(CommandType.ApplyCheat,
                player.Id, simulation.World.Tick, 0, -1, -1, 99, 5)).Outcome);
        }

        [Fact]
        public void TheCheatFlagSurvivesASave()
        {
            Simulation simulation = World(156, true);
            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);
            Assert.True(loaded.CheatsEnabled);

            Simulation straight = World(157, false);
            byte[] straightBytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(straight);
            Assert.False(GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(straightBytes, straight.Map).CheatsEnabled);
        }
    }
}
