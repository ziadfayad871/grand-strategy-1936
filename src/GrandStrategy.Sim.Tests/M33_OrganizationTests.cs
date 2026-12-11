using System;
using System.IO;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M33: the international bodies are real memberships with real effects: the exact bodies carry the
    /// published membership, membership pays in income, an aggressor loses its seat in a regional body and lands
    /// under United Nations sanctions, and a save reloads the same picture.</summary>
    public class M33_OrganizationTests
    {
        private static Simulation Modern(ulong seed)
        {
            ProvinceMap map = ProvinceMap.Load(RepoPaths.ModernMapFile);
            return Simulation.CreateNew(map, seed, new SimulationConfig(), SimFixture.NationByTag(map, "EGY"));
        }

        private static Organization Body(Simulation simulation, string id) { return simulation.World.Organization(id); }

        [Fact]
        public void TheExactBodiesCarryTheirPublishedMembership()
        {
            Simulation simulation = Modern(301);
            WorldState world = simulation.World;
            Assert.Equal(27, Body(simulation, "EU").Members.Count);
            Assert.Equal(11, Body(simulation, "OPEC").Members.Count);
            Assert.Equal(11, Body(simulation, "BRICS").Members.Count);
            Assert.Equal(19, Body(simulation, "G20").Members.Count);
            Assert.Equal(11, Body(simulation, "ASEAN").Members.Count);
            Assert.Equal(22, Body(simulation, "AL").Members.Count);
            Assert.Equal(55, Body(simulation, "AU").Members.Count);
            Assert.Equal(6, Body(simulation, "AU").Suspended.Count);
            // the published figure, not an approximation: 193 member states, Somaliland and the territories out
            Assert.Equal(193, Body(simulation, "UN").Members.Count);
            Assert.Equal(191, Body(simulation, "IMF").Members.Count);
            Assert.Equal(189, Body(simulation, "WB").Members.Count);

        }

        [Fact]
        public void The1936WorldCarriesTheLeagueOfNations()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 302);
            Organization league = simulation.World.Organization("LON");
            Assert.NotNull(league);
            Assert.True(league.Members.Count >= 40, "League members: " + league.Members.Count);
            byte germany = (byte)SimFixture.NationByTag(simulation.Map, "DEU");
            Assert.DoesNotContain(germany, league.Members);   // left in 1933
        }

        [Fact]
        public void MembershipPaysAndSanctionsCost()
        {
            Simulation simulation = Modern(303);
            WorldState world = simulation.World;
            byte egypt = world.PlayerNation;
            double plain = OrganizationSystem.IncomeMultiplier(world, egypt);
            Assert.True(plain >= 1.0, "a member is never below par: " + plain);

            Organization eu = Body(simulation, "EU");
            eu.Members.Add(egypt);
            double withEu = OrganizationSystem.IncomeMultiplier(world, egypt);
            Assert.True(withEu > plain + 0.1, "EU membership must add its bonus: " + withEu + " vs " + plain);

            Organization un = Body(simulation, "UN");
            un.Sanctioned.Add(egypt);
            double sanctioned = OrganizationSystem.IncomeMultiplier(world, egypt);
            Assert.True(sanctioned < withEu * 0.9, "sanctioned multiplier: " + sanctioned);
            un.Sanctioned.Clear();
        }

        [Fact]
        public void AnAggressorLosesItsSeatAndLandsUnderSanctions()
        {
            Simulation simulation = Modern(304);
            WorldState world = simulation.World;
            Organization arabLeague = Body(simulation, "AL");
            Assert.NotNull(arabLeague);

            // two members of the same regional body, one of them weak enough to be attacked without a coalition
            byte attacker = (byte)SimFixture.NationByTag(simulation.Map, "SAU");
            byte victim = (byte)SimFixture.NationByTag(simulation.Map, "COM");
            NationState attackerState = world.Nation(attacker);
            attackerState.Stability = 30;
            while (attackerState.Grievances.Length > victim && false) { }
            CommandResult war = simulation.Apply(new SimCommand(CommandType.DeclareWar, attacker, world.Tick, victim));
            Assert.Equal(CommandOutcome.Accepted, war.Outcome);
            attackerState.WarsDeclared = 1;

            OrganizationSystem.Monthly(simulation);
            Assert.Contains(attacker, arabLeague.Suspended);
            Assert.True(world.IsSanctioned(attacker), "the UN should have sanctioned the aggressor");
        }

        [Fact]
        public void ASaveReloadsIntoTheSameBodies()
        {
            Simulation simulation = Modern(305);
            byte[] bytes = simulation.Save();
            Simulation loaded = Simulation.Load(bytes, ProvinceMap.Load(RepoPaths.ModernMapFile), new SimulationConfig());
            Assert.Equal(simulation.World.Organizations.Count, loaded.World.Organizations.Count);
            Assert.Equal(simulation.World.Organization("EU").Members.Count, loaded.World.Organization("EU").Members.Count);
            Assert.Equal(simulation.World.Organization("AU").Suspended.Count, loaded.World.Organization("AU").Suspended.Count);
        }
    }
}
