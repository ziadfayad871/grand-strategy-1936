using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M21: several provinces can be picked at once, one building order reaches all of them, and the
    /// selection is part of the saved world.</summary>
    public class M21_BatchBuildTests
    {
        private static int OwnedProvince(Simulation simulation, NationState nation, int skip = -1)
        {
            WorldState world = simulation.World;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller == nation.Id && i != skip) return i;
            throw new InvalidOperationException("no province");
        }

        private static CommandResult Toggle(Simulation simulation, NationState nation, int provinceId)
        {
            return simulation.Apply(new SimCommand(CommandType.ToggleSelectProvince, nation.Id, simulation.World.Tick,
                0, provinceId));
        }

        [Fact]
        public void PickingTheSameProvinceTwiceDropsItAgain()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 61);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            int province = OwnedProvince(simulation, player);

            Assert.Equal(CommandOutcome.Accepted, Toggle(simulation, player, province).Outcome);
            Assert.Single(simulation.World.SelectedProvinces);
            Assert.Equal(CommandOutcome.Accepted, Toggle(simulation, player, province).Outcome);
            Assert.Empty(simulation.World.SelectedProvinces);
        }

        [Fact]
        public void AProvinceYouDoNotHoldCannotBePicked()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 62);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            int foreign = -1;
            for (int i = 0; i < simulation.World.Provinces.Length; i++)
                if (simulation.World.Provinces[i].Controller != player.Id) { foreign = i; break; }
            Assert.True(foreign >= 0);

            Assert.Equal(CommandOutcome.RejectedNotAllowed, Toggle(simulation, player, foreign).Outcome);
            Assert.Empty(simulation.World.SelectedProvinces);
        }

        [Fact]
        public void OneOrderBuildsInEveryPickedProvinceAndChargesForEach()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 63);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            int first = OwnedProvince(simulation, player);
            int second = OwnedProvince(simulation, player, first);
            simulation.World.Provinces[first].Building = 0;
            simulation.World.Provinces[second].Building = 0;
            player.Treasury = 1000;
            Toggle(simulation, player, first);
            Toggle(simulation, player, second);

            BuildingSpec farm = Buildings.Of(BuildingKind.Farm);
            CommandResult result = simulation.Apply(new SimCommand(CommandType.BatchBuild, player.Id,
                simulation.World.Tick, 0, -1, -1, (int)BuildingKind.Farm));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal((byte)BuildingKind.Farm, simulation.World.Provinces[first].Building);
            Assert.Equal((byte)BuildingKind.Farm, simulation.World.Provinces[second].Building);
            Assert.Equal(1000 - farm.Cost * 2, player.Treasury);
        }

        [Fact]
        public void AProvinceThatAlreadyHasABuildingIsSkippedNotFailed()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 64);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            int busy = OwnedProvince(simulation, player);
            int free = OwnedProvince(simulation, player, busy);
            simulation.World.Provinces[busy].Building = (byte)BuildingKind.Farm;
            simulation.World.Provinces[busy].BuildProgress = 20;
            simulation.World.Provinces[free].Building = 0;
            player.Treasury = 1000;
            Toggle(simulation, player, busy);
            Toggle(simulation, player, free);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.BatchBuild, player.Id,
                simulation.World.Tick, 0, -1, -1, (int)BuildingKind.Market));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal((byte)BuildingKind.Market, simulation.World.Provinces[free].Building);
            Assert.Equal(20, simulation.World.Provinces[busy].BuildProgress);
        }

        [Fact]
        public void WithoutMoneyNotOneProvinceIsBuiltIn()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 65);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            int province = OwnedProvince(simulation, player);
            simulation.World.Provinces[province].Building = 0;
            player.Treasury = 0;
            Toggle(simulation, player, province);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.BatchBuild, player.Id,
                simulation.World.Tick, 0, -1, -1, (int)BuildingKind.Farm));

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Equal(0, simulation.World.Provinces[province].Building);
        }

        [Fact]
        public void TheSelectionSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 66);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            int province = OwnedProvince(simulation, player);
            Toggle(simulation, player, province);

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Single(loaded.SelectedProvinces);
            Assert.Equal(province, loaded.SelectedProvinces[0]);
        }
    }
}
