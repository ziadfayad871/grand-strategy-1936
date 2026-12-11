using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M32: the alliance screen's orders are engine orders. A bloc has a mark, a level and a power read
    /// from the world; a member can be invited in, and a member can be helped with money or weapons.</summary>
    public class M32_AllianceScreenTests
    {
        private static Simulation Modern(ulong seed)
        {
            ProvinceMap map = ProvinceMap.Load(RepoPaths.ModernMapFile);
            return Simulation.CreateNew(map, seed, new SimulationConfig(), SimFixture.NationByTag(map, "USA"));
        }

        private static Alliance BlocOf(Simulation simulation, string name)
        {
            for (int i = 0; i < simulation.World.Alliances.Count; i++)
                if (simulation.World.Alliances[i].NameArabic == name) return simulation.World.Alliances[i];
            return null;
        }

        [Fact]
        public void EveryBlocCarriesItsOwnMark()
        {
            Simulation simulation = Modern(201);
            for (int i = 0; i < simulation.World.Alliances.Count; i++)
                Assert.False(string.IsNullOrEmpty(simulation.World.Alliances[i].Emblem),
                    "no emblem on " + simulation.World.Alliances[i].NameArabic);
        }

        [Fact]
        public void PowerAndLevelFollowTheMembers()
        {
            Simulation simulation = Modern(202);
            WorldState world = simulation.World;
            Alliance nato = BlocOf(simulation, "الناتو");
            Assert.NotNull(nato);
            int power = Alliances.Power(world, nato);
            Assert.True(power > 0, "power: " + power);
            Assert.InRange(Alliances.Level(power), 1, 5);

            // losing members must lower the bloc: take every member but the player out of it
            int before = power;
            byte player = world.PlayerNation;
            nato.Members.Clear();
            nato.Members.Add(player);
            Assert.True(Alliances.Power(world, nato) < before);
        }

        [Fact]
        public void AWeakNeighbourCanBeInvitedAndTheBlocGrows()
        {
            Simulation simulation = Modern(203);
            WorldState world = simulation.World;
            Alliance nato = BlocOf(simulation, "الناتو");
            Assert.NotNull(nato);
            byte player = world.PlayerNation;
            NationState me = world.Nation(player);
            me.Treasury = 500;

            // the smallest independent nation that is not already in a bloc and does not resent the player
            byte candidate = 0;
            int best = int.MaxValue;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState other = world.Nations[i];
                if (other == null || other.IsDefeated || other.Id == player) continue;
                if (world.AllianceOf(other.Id) != null) continue;
                if (other.Grievances[player] > 60) continue;
                if (me.IsAtWarWith(other.Id)) continue;
                int provinces = world.CountControlledBy(other.Id);
                if (provinces <= 0 || provinces >= best) continue;
                best = provinces; candidate = other.Id;
            }
            Assert.True(candidate != 0, "no candidate found");

            int before = nato.Members.Count;
            CommandResult result = simulation.Apply(new SimCommand(CommandType.InviteAlliance, player, world.Tick, candidate));
            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(before + 1, nato.Members.Count);
            Assert.Contains(candidate, nato.Members);
            Assert.True(nato.Contains(candidate));
        }

        [Fact]
        public void MoneyAndWeaponsReachAMember()
        {
            Simulation simulation = Modern(204);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState me = world.Nation(player);
            Alliance nato = BlocOf(simulation, "الناتو");
            byte ally = 0;
            for (int i = 0; i < nato.Members.Count; i++)
                if (nato.Members[i] != player) { ally = nato.Members[i]; break; }
            Assert.True(ally != 0);

            NationState other = world.Nation(ally);
            me.Treasury = 300;
            int mineBefore = me.Treasury, theirsBefore = other.Treasury;
            CommandResult money = simulation.Apply(new SimCommand(CommandType.AidAlly, player, world.Tick, ally, -1, 0, 40, 0));
            Assert.Equal(CommandOutcome.Accepted, money.Outcome);
            Assert.Equal(mineBefore - 40, me.Treasury);
            Assert.Equal(theirsBefore + 40, other.Treasury);

            me.Weapons = 30;
            int weaponsBefore = other.Weapons;
            CommandResult arms = simulation.Apply(new SimCommand(CommandType.AidAlly, player, world.Tick, ally, -1, 0, 10, 1));
            Assert.Equal(CommandOutcome.Accepted, arms.Outcome);
            Assert.Equal(weaponsBefore + 10, other.Weapons);
            Assert.Equal(20, me.Weapons);
        }

        [Fact]
        public void AidToANationOutsideTheBlocIsRefused()
        {
            Simulation simulation = Modern(205);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState me = world.Nation(player);
            me.Treasury = 300;
            byte outsider = 0;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState other = world.Nations[i];
                if (other == null || other.IsDefeated || other.Id == player) continue;
                if (world.AllianceOf(other.Id) != null) continue;
                if (world.CountControlledBy(other.Id) <= 0) continue;
                outsider = other.Id; break;
            }
            Assert.True(outsider != 0);
            CommandResult result = simulation.Apply(new SimCommand(CommandType.AidAlly, player, world.Tick, outsider, -1, 0, 40, 0));
            Assert.Equal(CommandOutcome.RejectedNotAllowed, result.Outcome);
        }
    }
}
