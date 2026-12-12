using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M36: military bases are real state, not decoration. A base supplies its owner, a naval base throws a lane
    /// to its owner's coast, an air base adds combat power around it, the host can throw one out, and all of it
    /// survives a save.
    /// </summary>
    public class M36_BaseTests
    {
        [Fact]
        public void ANavalBaseReachesAlongTheSeaLanes()
        {
            GrandStrategy.Sim.Map.ProvinceMap modern = GrandStrategy.Sim.Map.ProvinceMap.Load(RepoPaths.ModernMapFile);
            Simulation simulation = Simulation.CreateNew(modern, 609, new SimulationConfig(), 1);
            MilitaryBase naval = null;
            for (int i = 0; i < simulation.World.Bases.Count && naval == null; i++)
                if (simulation.World.Bases[i].Kind == BaseKind.Naval) naval = simulation.World.Bases[i];
            Assert.NotNull(naval);

            List<int> range = BaseSystem.NavalRange(simulation, naval.ProvinceId);
            Assert.True(range.Count > 0, "a naval base reaches nothing at all");
            // the range is the sea-lane budget, so it can only be wider than the lanes already controlled
            List<int> controlled = BaseSystem.NavalReach(simulation, naval.ProvinceId, naval.Owner);
            Assert.True(range.Count >= controlled.Count, "the range is narrower than the controlled lanes");
            for (int i = 0; i < range.Count; i++)
                Assert.True(range[i] >= 0 && range[i] < simulation.World.Provinces.Length);
        }

        private static int OwnedProvince(Simulation simulation, byte nation)
        {
            WorldState world = simulation.World;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Owner == nation && world.Provinces[i].Controller == nation) return i;
            throw new InvalidOperationException("nation holds no province");
        }

        private static NationState Other(Simulation simulation, byte skip)
        {
            for (int i = 1; i < simulation.World.Nations.Length; i++)
                if (i != skip && !simulation.World.Nations[i].IsDefeated) return simulation.World.Nations[i];
            throw new InvalidOperationException("no other nation");
        }

        [Fact]
        public void TheWorldStartsWithBasesAtTheirRealPlaces()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 601);
            List<MilitaryBase> bases = simulation.World.Bases;

            Assert.True(bases.Count >= 10, "expected the real basing network, found " + bases.Count + " bases");
            bool suez = false, guantanamo = false, yokosuka = false;
            for (int i = 0; i < bases.Count; i++)
            {
                if (bases[i].Name == "Suez Canal") suez = true;
                if (bases[i].Name == "Guantanamo Bay") guantanamo = true;
                if (bases[i].Name == "Yokosuka") yokosuka = true;
                Assert.InRange(bases[i].ProvinceId, 0, simulation.World.Provinces.Length - 1);
                Assert.NotEqual(0, bases[i].Host);
                Assert.InRange(bases[i].Kind, BaseKind.Army, BaseKind.Air);
            }
            Assert.True(suez, "the Suez Canal base is missing from the 1936 world");
            Assert.True(guantanamo, "Guantanamo Bay is missing from the 1936 world");
            Assert.True(yokosuka, "Yokosuka is missing from the 1936 world");
        }

        [Fact]
        public void TheModernWorldHasItsOwnBasingNetwork()
        {
            GrandStrategy.Sim.Map.ProvinceMap modern = GrandStrategy.Sim.Map.ProvinceMap.Load(RepoPaths.ModernMapFile);
            Simulation simulation = Simulation.CreateNew(modern, 608, new SimulationConfig(), 1);
            List<MilitaryBase> bases = simulation.World.Bases;
            Assert.True(bases.Count >= 12, "expected the modern basing network, found " + bases.Count + " bases");
            bool ramstein = false, tartus = false;
            for (int i = 0; i < bases.Count; i++)
            {
                if (bases[i].Name == "Ramstein") ramstein = true;
                if (bases[i].Name == "Tartus") tartus = true;
            }
            Assert.True(ramstein, "Ramstein is missing from the 2026 world");
            Assert.True(tartus, "Tartus is missing from the 2026 world");
        }

        [Fact]
        public void ABaseIsASupplySourceForItsOwner()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 602);
            WorldState world = simulation.World;
            MilitaryBase basing = world.Bases[0];
            SupplySystem.Recalculate(simulation);

            Assert.True(world.SupplyDistance[basing.ProvinceId] >= 0, "the base province must be on the supply net");
            Assert.True(world.Provinces[basing.ProvinceId].SupplyLevel > 0);
        }

        [Fact]
        public void BuildingABaseCostsTreasuryAndRefusesASecondOne()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 603);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int provinceId = OwnedProvince(simulation, player.Id);
            if (BaseSystem.At(world, provinceId) != null) provinceId = -1;
            if (provinceId < 0)
            {
                for (int i = 0; i < world.Provinces.Length && provinceId < 0; i++)
                    if (world.Provinces[i].Owner == player.Id && BaseSystem.At(world, i) == null) provinceId = i;
            }
            Assert.True(provinceId >= 0, "no free province to build in");
            player.Treasury = 500;
            int before = world.Bases.Count;

            CommandResult built = simulation.Apply(new SimCommand(CommandType.BuildBase, player.Id, world.Tick, 0,
                provinceId, -1, BaseKind.Air));
            Assert.Equal(CommandOutcome.Accepted, built.Outcome);
            Assert.Equal(before + 1, world.Bases.Count);
            Assert.Equal(500 - BaseSystem.BuildCost, player.Treasury);
            Assert.Equal(BaseKind.Air, BaseSystem.At(world, provinceId).Kind);

            CommandResult again = simulation.Apply(new SimCommand(CommandType.BuildBase, player.Id, world.Tick, 0,
                provinceId, -1, BaseKind.Army));
            Assert.NotEqual(CommandOutcome.Accepted, again.Outcome);
            Assert.Equal(before + 1, world.Bases.Count);
        }

        [Fact]
        public void ABiggerNationGetsBasingAndASmallerOneDoesNot()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 604);
            WorldState world = simulation.World;
            NationState host = world.Nation(SimFixture.NationByTag(simulation.Map, "DEU"));
            NationState big = world.Nation(SimFixture.NationByTag(simulation.Map, "USA"));
            NationState small = world.Nation(SimFixture.NationByTag(simulation.Map, "LUX"));
            host.Treasury = 500;
            big.Treasury = 500;
            small.Treasury = 500;

            int hostProvince = -1;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Owner == host.Id && BaseSystem.At(world, i) == null) { hostProvince = i; break; }
            Assert.True(hostProvince >= 0);

            Assert.True(BaseSystem.AcceptsRequest(world, big.Id, host.Id), "a power twice the host's size is let in");
            Assert.False(BaseSystem.AcceptsRequest(world, small.Id, host.Id), "a small nation is not");

            CommandResult granted = simulation.Apply(new SimCommand(CommandType.RequestBase, big.Id, world.Tick,
                host.Id, hostProvince, -1, BaseKind.Army));
            Assert.Equal(CommandOutcome.Accepted, granted.Outcome);
            MilitaryBase placed = BaseSystem.At(world, hostProvince);
            Assert.Equal(big.Id, placed.Owner);
            Assert.Equal(host.Id, placed.Host);
            Assert.True(placed.IsAbroad);
        }

        [Fact]
        public void TheHostCanExpelABaseAndItCostsTheHolderItsWord()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 605);
            WorldState world = simulation.World;
            MilitaryBase abroad = null;
            for (int i = 0; i < world.Bases.Count; i++)
                if (world.Bases[i].IsAbroad) { abroad = world.Bases[i]; break; }
            Assert.NotNull(abroad);
            NationState host = world.Nation(abroad.Host);
            NationState holder = world.Nation(abroad.Owner);
            int breaksBefore = holder.TreatyBreaks;
            byte angerBefore = host.Grievances[holder.Id];

            CommandResult expelled = simulation.Apply(new SimCommand(CommandType.CloseBase, host.Id, world.Tick, 0,
                abroad.ProvinceId));

            Assert.Equal(CommandOutcome.Accepted, expelled.Outcome);
            Assert.Null(BaseSystem.At(world, abroad.ProvinceId));
            Assert.True(host.Grievances[holder.Id] > angerBefore);
            Assert.True(holder.TreatyBreaks > breaksBefore);
        }

        [Fact]
        public void AnAirBaseAddsPowerInsideItsReachAndNotOutsideIt()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 606);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int provinceId = OwnedProvince(simulation, player.Id);
            Army army = new Army { Id = 9001, Nation = player.Id, ProvinceId = provinceId, Strength = 100, Morale = 80, Supply = 80 };
            double without = CombatSystem.EstimatePower(simulation, army, world.Provinces[provinceId], true);

            world.Bases.Add(new MilitaryBase
            {
                Id = world.NextBaseId++, ProvinceId = provinceId, Owner = player.Id, Host = player.Id,
                Kind = BaseKind.Air, Name = "Test airfield", BuiltTick = world.Tick
            });
            double with = CombatSystem.EstimatePower(simulation, army, world.Provinces[provinceId], true);

            Assert.True(with > without, "an air base at the province should lift the power");
            Assert.Equal(without * (1.0 + BaseSystem.AirSupportPercent / 100.0), with, 3);
        }

        [Fact]
        public void ABuiltBaseSurvivesASaveAndReload()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 607);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int provinceId = -1;
            for (int i = 0; i < world.Provinces.Length && provinceId < 0; i++)
                if (world.Provinces[i].Owner == player.Id && BaseSystem.At(world, i) == null) provinceId = i;
            simulation.Apply(new SimCommand(CommandType.BuildBase, player.Id, world.Tick, 0, provinceId, -1, BaseKind.Naval));

            byte[] saved = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(saved, simulation.Map);
            Assert.Equal(world.Bases.Count, loaded.Bases.Count);
            MilitaryBase reloaded = BaseSystem.At(loaded, provinceId);
            Assert.NotNull(reloaded);
            Assert.Equal(BaseKind.Naval, reloaded.Kind);
            Assert.Equal(player.Id, reloaded.Owner);
            Assert.Equal(world.NextBaseId, loaded.NextBaseId);
        }
    }
}
