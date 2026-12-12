using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// An alliance is a promise with a price: an ally is dragged into your war, and an ally that outgrows a partner
    /// who is losing walks out. A blockade is not a label either: it cuts the enemy's supply as well as its money.
    /// </summary>
    public class M15_AllianceAndBlockadeTests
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

        private static Alliance JoinBloc(WorldState world, int id, byte a, byte b)
        {
            Alliance bloc = new Alliance
            {
                Id = id, NameArabic = "تحالف اختبار", Emblem = "", LeadTag = "",
                Members = new List<byte> { a, b }
            };
            world.Alliances.Add(bloc);
            world.Nation(a).Allies.Add(b);
            world.Nation(b).Allies.Add(a);
            return bloc;
        }

        [Fact]
        public void AnAllyIsDraggedIntoTheWarWithYou()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte ally = Tag("LBY");
            byte enemy = Tag("ISR");
            JoinBloc(world, 900, world.PlayerNation, ally);

            simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation, world.Tick, enemy));

            Assert.True(world.Nation(world.PlayerNation).IsAtWarWith(enemy));
            Assert.True(world.Nation(ally).IsAtWarWith(enemy), "the ally has to be in the war, not on the fence");
        }

        [Fact]
        public void AStrongMemberLeavesAPartnerThatIsLosing()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte strong = Tag("ISR");
            Alliance bloc = JoinBloc(world, 901, world.PlayerNation, strong);

            // the ally is many times stronger, and the player is finished
            world.Armies.Add(new Army
            {
                Id = 9000, Nation = strong, ProvinceId = 0, Strength = 500000, Morale = 100, Supply = 100
            });
            world.Nation(world.PlayerNation).WarExhaustion = 90;

            int risk = AllyBetrayal.Risk(world, strong, world.PlayerNation);
            Assert.True(risk >= AllyBetrayal.RiskToLeave, "risk was " + risk);

            // the member that walks out is the strong one: the weak partner is the one left standing alone
            for (int month = 0; month < 60 && bloc.Members.Contains(strong); month++)
                AllyBetrayal.Monthly(simulation);

            Assert.False(bloc.Members.Contains(strong), "the strong member should have walked out");
            Assert.False(world.Nation(strong).IsAlliedWith(world.PlayerNation));
        }

        [Fact]
        public void AWeakAllyIsNotAtRiskOfLeaving()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte small = Tag("LBY");
            JoinBloc(world, 902, world.PlayerNation, small);
            Assert.True(AllyBetrayal.Risk(world, small, world.PlayerNation) < AllyBetrayal.RiskToLeave);
        }

        [Fact]
        public void ABlockadeCutsSupplyAsWellAsIncome()
        {
            Simulation simulation = Start();
            WorldState world = simulation.World;
            byte enemy = Tag("ISR");
            simulation.Apply(new SimCommand(CommandType.DeclareWar, world.PlayerNation, world.Tick, enemy));

            int coast = -1;
            for (int p = 0; p < world.Provinces.Length && coast < 0; p++)
            {
                if (world.Provinces[p].Controller != world.PlayerNation) continue;
                if (world.Provinces[p].IsCapital) continue;
                if (simulation.Sea.Count(p) > 0) coast = p;
            }
            Assert.True(coast >= 0);

            SupplySystem.Recalculate(simulation);
            int before = world.Provinces[coast].SupplyLevel;

            world.Fleets.Add(new Fleet
            {
                Id = 9001, Nation = enemy, ProvinceId = coast, Ships = 60, Mission = FleetMission.Blockade
            });
            SupplySystem.Recalculate(simulation);
            int after = world.Provinces[coast].SupplyLevel;

            Assert.True(after < before, "supply went from " + before + " to " + after);
            Assert.True(NavySystem.BlockadeMultiplier(world, world.PlayerNation) < 1.0);
        }
    }
}
