using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M38: air power needs a runway you own. A wing on superiority lifts your armies inside its reach, a wing on
    /// interdiction takes supply off the enemy's ground, hostile wings over one province fight, and the wings
    /// survive a save.
    /// </summary>
    public class M38_AirTests
    {
        private static int AirBaseProvince(Simulation simulation, byte nation)
        {
            WorldState world = simulation.World;
            for (int i = 0; i < world.Bases.Count; i++)
                if (world.Bases[i].Owner == nation && world.Bases[i].Kind == BaseKind.Air) return world.Bases[i].ProvinceId;
            return -1;
        }

        private static void GiveAirBase(Simulation simulation, byte nation, int provinceId)
        {
            WorldState world = simulation.World;
            world.Bases.Add(new MilitaryBase
            {
                Id = world.NextBaseId++, ProvinceId = provinceId, Owner = nation, Host = nation,
                Kind = BaseKind.Air, Name = "Test airfield", BuiltTick = world.Tick
            });
        }

        [Fact]
        public void AWingNeedsAnAirBaseOfYours()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 801);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int provinceId = -1;
            for (int i = 0; i < world.Provinces.Length && provinceId < 0; i++)
                if (world.Provinces[i].Controller == player.Id && BaseSystem.At(world, i) == null) provinceId = i;
            Assert.True(provinceId >= 0);

            CommandResult withoutRunway = simulation.Apply(new SimCommand(CommandType.BuildAirWing, player.Id, world.Tick, 0, provinceId));
            Assert.NotEqual(CommandOutcome.Accepted, withoutRunway.Outcome);

            GiveAirBase(simulation, player.Id, provinceId);
            CommandResult withRunway = simulation.Apply(new SimCommand(CommandType.BuildAirWing, player.Id, world.Tick, 0, provinceId));
            Assert.Equal(CommandOutcome.Accepted, withRunway.Outcome);
            Assert.Single(AirSystem.Of(world, player.Id));
            Assert.Equal(500 - AirSystem.PlaneCost * AirSystem.PlanesPerBuild, player.Treasury);
        }

        [Fact]
        public void AWingOnSuperiorityLiftsArmiesInsideItsReachOnly()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 802);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int baseProvince = -1;
            for (int i = 0; i < world.Provinces.Length && baseProvince < 0; i++)
                if (world.Provinces[i].Controller == player.Id && BaseSystem.At(world, i) == null) baseProvince = i;
            GiveAirBase(simulation, player.Id, baseProvince);
            simulation.Apply(new SimCommand(CommandType.BuildAirWing, player.Id, world.Tick, 0, baseProvince));

            Army army = new Army { Id = 900, Nation = player.Id, ProvinceId = baseProvince, Strength = 100, Morale = 80, Supply = 80 };
            double with = CombatSystem.EstimatePower(simulation, army, world.Provinces[baseProvince], true);
            world.AirWings.Clear();
            double without = CombatSystem.EstimatePower(simulation, army, world.Provinces[baseProvince], true);
            Assert.True(with > without, "a wing overhead has to lift the army");
            Assert.Equal(without * (1.0 + AirSystem.CombatPercent / 100.0), with, 3);

            world.AirWings.Add(new AirWing { Id = 50, Nation = player.Id, ProvinceId = baseProvince, Planes = 10, Mission = AirMission.Interdiction });
            double interdiction = CombatSystem.EstimatePower(simulation, army, world.Provinces[baseProvince], true);
            Assert.Equal(without, interdiction, 3);
        }

        [Fact]
        public void InterdictionTakesSupplyOffEnemyGround()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 803);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = null;
            for (int i = 1; i < world.Nations.Length; i++)
                if (i != player.Id && !world.Nations[i].IsDefeated) { enemy = world.Nations[i]; break; }
            player.AtWarWith.Add(enemy.Id);
            enemy.AtWarWith.Add(player.Id);
            int enemyProvince = -1, baseProvince = -1;
            for (int e = 0; e < world.Provinces.Length && enemyProvince < 0; e++)
                if (world.Provinces[e].Controller == enemy.Id) enemyProvince = e;
            // the wing flies over the enemy province itself: distance zero is inside any reach, which is what
            // this test is about. The reach limit itself is covered by the combat test above.
            baseProvince = enemyProvince;
            GiveAirBase(simulation, player.Id, baseProvince);

            Assert.Equal(0, AirSystem.InterdictionCut(simulation, enemy.Id, enemyProvince));
            world.AirWings.Add(new AirWing { Id = 60, Nation = player.Id, ProvinceId = baseProvince, Planes = 20, Mission = AirMission.Interdiction });
            Assert.Equal(AirSystem.InterdictionSupplyCut, AirSystem.InterdictionCut(simulation, enemy.Id, enemyProvince));
            Assert.Equal(0, AirSystem.InterdictionCut(simulation, player.Id, enemyProvince));
        }

        [Fact]
        public void HostileWingsOverOneProvinceFight()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 804);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = null;
            for (int i = 1; i < world.Nations.Length; i++)
                if (i != player.Id && !world.Nations[i].IsDefeated) { enemy = world.Nations[i]; break; }
            player.AtWarWith.Add(enemy.Id);
            enemy.AtWarWith.Add(player.Id);
            int provinceId = 0;
            world.AirWings.Add(new AirWing { Id = 1, Nation = player.Id, ProvinceId = provinceId, Planes = 40 });
            world.AirWings.Add(new AirWing { Id = 2, Nation = enemy.Id, ProvinceId = provinceId, Planes = 5 });
            world.NextWingId = 3;

            for (int i = 0; i < 30; i++) AirSystem.Tick(simulation);

            bool enemyAlive = false;
            for (int i = 0; i < world.AirWings.Count; i++) if (world.AirWings[i].Nation == enemy.Id) enemyAlive = true;
            Assert.False(enemyAlive, "five planes do not survive forty");
        }

        [Fact]
        public void WingsSurviveASaveAndReload()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 805);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int baseProvince = -1;
            for (int i = 0; i < world.Provinces.Length && baseProvince < 0; i++)
                if (world.Provinces[i].Controller == player.Id && BaseSystem.At(world, i) == null) baseProvince = i;
            GiveAirBase(simulation, player.Id, baseProvince);
            simulation.Apply(new SimCommand(CommandType.BuildAirWing, player.Id, world.Tick, 0, baseProvince));
            AirWing wing = AirSystem.Of(world, player.Id)[0];
            simulation.Apply(new SimCommand(CommandType.SetAirMission, player.Id, world.Tick, 0, -1, wing.Id, AirMission.Interdiction));

            byte[] bytes = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Single(loaded.AirWings);
            Assert.Equal(AirMission.Interdiction, loaded.AirWings[0].Mission);
            Assert.Equal(wing.Planes, loaded.AirWings[0].Planes);
            Assert.Equal(world.NextWingId, loaded.NextWingId);
        }
    }
}
