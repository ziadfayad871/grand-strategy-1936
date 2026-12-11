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
    /// M37: the sea is a place. Ships are bought, fleets sail the sea links, two hostile fleets in one province
    /// fight, a blockade cuts the enemy's money, an escort blunts it, and no army crosses water its nation does
    /// not hold.
    /// </summary>
    public class M37_NavyTests
    {
        private static int CoastalOwnedBy(Simulation simulation, byte nation)
        {
            for (int i = 0; i < simulation.World.Provinces.Length; i++)
                if (simulation.World.Provinces[i].Controller == nation && simulation.Map.Provinces[i].IsCoastal) return i;
            return -1;
        }

        [Fact]
        public void AFleetCostsTreasuryAndNeedsACoast()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 701);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int coast = CoastalOwnedBy(simulation, player.Id);
            Assert.True(coast >= 0, "the player needs one coastal province for this test");

            CommandResult built = simulation.Apply(new SimCommand(CommandType.BuildFleet, player.Id, world.Tick, 0, coast));
            Assert.Equal(CommandOutcome.Accepted, built.Outcome);
            Assert.Single(NavySystem.Of(world, player.Id));
            Assert.Equal(500 - NavySystem.ShipCost * NavySystem.ShipsPerBuild, player.Treasury);

            int inland = -1;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller == player.Id && !simulation.Map.Provinces[i].IsCoastal) { inland = i; break; }
            if (inland >= 0)
            {
                CommandResult refused = simulation.Apply(new SimCommand(CommandType.BuildFleet, player.Id, world.Tick, 0, inland));
                Assert.NotEqual(CommandOutcome.Accepted, refused.Outcome);
            }
        }

        [Fact]
        public void AFleetSailsAlongASeaLinkAndNotAcrossLand()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 702);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int coast = CoastalOwnedBy(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.BuildFleet, player.Id, world.Tick, 0, coast));
            Fleet fleet = NavySystem.Of(world, player.Id)[0];
            List<int> reach = NavySystem.Reachable(simulation, coast);
            Assert.NotEmpty(reach);

            CommandResult sail = simulation.Apply(new SimCommand(CommandType.MoveFleet, player.Id, world.Tick, 0, reach[0], fleet.Id));
            Assert.Equal(CommandOutcome.Accepted, sail.Outcome);
            Assert.True(fleet.IsMoving);

            int inland = -1;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (!simulation.Map.Provinces[i].IsCoastal && !simulation.Map.AreAdjacent(coast, i)) { inland = i; break; }
            if (inland >= 0)
            {
                CommandResult refused = simulation.Apply(new SimCommand(CommandType.MoveFleet, player.Id, world.Tick, 0, inland, fleet.Id));
                Assert.NotEqual(CommandOutcome.Accepted, refused.Outcome);
            }
        }

        [Fact]
        public void TwoHostileFleetsInOneProvinceFightAndOneGoesDown()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 703);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState other = null;
            for (int i = 1; i < world.Nations.Length; i++)
                if (i != player.Id && !world.Nations[i].IsDefeated) { other = world.Nations[i]; break; }
            int coast = CoastalOwnedBy(simulation, player.Id);
            world.Fleets.Add(new Fleet { Id = 1, Nation = player.Id, ProvinceId = coast, Ships = 20, Strength = 20 * NavySystem.StrengthPerShip });
            world.Fleets.Add(new Fleet { Id = 2, Nation = other.Id, ProvinceId = coast, Ships = 4, Strength = 4 * NavySystem.StrengthPerShip });
            world.NextFleetId = 3;
            player.AtWarWith.Add(other.Id);
            other.AtWarWith.Add(player.Id);
            int before = world.Fleets.Count;

            for (int i = 0; i < 40; i++) NavySystem.Tick(simulation);

            Assert.True(world.Fleets.Count < before || world.Fleets[0].Ships < 20, "the fight has to cost somebody ships");
            bool enemyAlive = false;
            for (int i = 0; i < world.Fleets.Count; i++) if (world.Fleets[i].Nation == other.Id) enemyAlive = true;
            Assert.False(enemyAlive, "four hulls do not survive twenty");
        }

        [Fact]
        public void ABlockadeCutsIncomeAndAnEscortBluntsIt()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 704);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = null;
            for (int i = 1; i < world.Nations.Length; i++)
                if (i != player.Id && !world.Nations[i].IsDefeated) { enemy = world.Nations[i]; break; }
            int coast = CoastalOwnedBy(simulation, player.Id);
            player.AtWarWith.Add(enemy.Id);
            enemy.AtWarWith.Add(player.Id);

            Assert.Equal(1.0, NavySystem.BlockadeMultiplier(world, player.Id), 3);

            world.Fleets.Add(new Fleet { Id = 1, Nation = enemy.Id, ProvinceId = coast, Ships = 10, Strength = 20, Mission = FleetMission.Blockade });
            double cut = NavySystem.BlockadeMultiplier(world, player.Id);
            Assert.True(cut < 1.0, "a blockader has to cost money");

            world.Fleets.Add(new Fleet { Id = 2, Nation = player.Id, ProvinceId = coast, Ships = 10, Strength = 20, Mission = FleetMission.Escort });
            double escorted = NavySystem.BlockadeMultiplier(world, player.Id);
            Assert.True(escorted > cut, "an escort has to blunt the blockade");
            Assert.True(escorted <= 1.0);
        }

        [Fact]
        public void AnArmyCannotCrossWaterItsNationDoesNotHold()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 705);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int from = -1, to = -1;
            for (int i = 0; i < world.Provinces.Length && from < 0; i++)
            {
                if (world.Provinces[i].Controller != player.Id || !simulation.Map.Provinces[i].IsCoastal) continue;
                List<int> reach = NavySystem.Reachable(simulation, i);
                for (int r = 0; r < reach.Count; r++)
                {
                    int candidate = reach[r];
                    if (simulation.Map.AreAdjacent(i, candidate)) continue;
                    if (world.Provinces[candidate].Controller == player.Id) continue;
                    from = i; to = candidate; break;
                }
            }
            Assert.True(from >= 0 && to >= 0, "the map needs one sea crossing for this test");

            Army army = new Army { Id = 500, Nation = player.Id, ProvinceId = from, Strength = 10, Morale = 80, Supply = 80 };
            world.Armies.Add(army);
            world.NextArmyId = 501;
            // the far shore belongs to someone we are fighting, so the only thing in the way is the water
            NationState enemy = null;
            for (int i = 1; i < world.Nations.Length; i++)
                if (i != player.Id && !world.Nations[i].IsDefeated) { enemy = world.Nations[i]; break; }
            world.Provinces[to].Controller = enemy.Id;
            world.Provinces[to].Owner = enemy.Id;
            player.AtWarWith.Add(enemy.Id);
            enemy.AtWarWith.Add(player.Id);

            CommandResult withoutFleet = simulation.Apply(new SimCommand(CommandType.MoveArmy, player.Id, world.Tick, 0, to, army.Id));
            Assert.NotEqual(CommandOutcome.Accepted, withoutFleet.Outcome);

            world.Fleets.Add(new Fleet { Id = 1, Nation = player.Id, ProvinceId = to, Ships = 10, Strength = 20 });
            CommandResult withFleet = simulation.Apply(new SimCommand(CommandType.MoveArmy, player.Id, world.Tick, 0, to, army.Id));
            Assert.Equal(CommandOutcome.Accepted, withFleet.Outcome);
        }

        [Fact]
        public void FleetsSurviveASaveAndReload()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 706);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 500;
            int coast = CoastalOwnedBy(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.BuildFleet, player.Id, world.Tick, 0, coast));
            Fleet fleet = NavySystem.Of(world, player.Id)[0];
            simulation.Apply(new SimCommand(CommandType.SetFleetMission, player.Id, world.Tick, 0, -1, fleet.Id, FleetMission.Blockade));

            byte[] bytes = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Single(loaded.Fleets);
            Assert.Equal(FleetMission.Blockade, loaded.Fleets[0].Mission);
            Assert.Equal(fleet.Ships, loaded.Fleets[0].Ships);
            Assert.Equal(world.NextFleetId, loaded.NextFleetId);
        }
    }
}
