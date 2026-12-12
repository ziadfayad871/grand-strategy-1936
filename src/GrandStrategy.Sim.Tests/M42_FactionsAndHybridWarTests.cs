using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.Politics;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M42: the four factions have moods and weight that decisions move and a save keeps, and the hybrid war has a
    /// third arm that costs money and can be traced back.
    /// </summary>
    public class M42_FactionsAndHybridWarTests
    {
        [Fact]
        public void AWarPleasesTheOfficersAndAngersTheWorkers()
        {
            Simulation simulation = SimFixture.NewSimulation();
            NationState nation = simulation.World.Nation(simulation.World.PlayerNation);
            int armyBefore = nation.FactionMood[(int)Faction.Army];
            int workersBefore = nation.FactionMood[(int)Faction.Workers];

            FactionSystem.OnWarDeclared(nation);
            Assert.True(nation.FactionMood[(int)Faction.Army] > armyBefore);
            Assert.True(nation.FactionMood[(int)Faction.Workers] < workersBefore);

            int taxBefore = nation.FactionMood[(int)Faction.Workers];
            FactionSystem.OnTaxSet(nation, 70);
            Assert.True(nation.FactionMood[(int)Faction.Workers] < taxBefore);
        }

        [Fact]
        public void InfluenceComesFromTheCountryAndAMoodSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation();
            NationState nation = simulation.World.Nation(simulation.World.PlayerNation);
            FactionSystem.Recompute(simulation, nation);
            for (int f = 0; f < FactionSystem.Count; f++)
                Assert.InRange(nation.FactionInfluence[f], 5, 95);
            // a country with soldiers has an army faction with weight, not a placeholder
            Assert.True(nation.FactionInfluence[(int)Faction.Army] > 5);

            nation.FactionMood[(int)Faction.Clergy] = 12;
            nation.FactionInfluence[(int)Faction.Clergy] = 70;
            byte[] saved = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(saved, SimFixture.Map);
            NationState again = loaded.Nation(nation.Id);
            Assert.Equal(12, again.FactionMood[(int)Faction.Clergy]);
            Assert.Equal(70, again.FactionInfluence[(int)Faction.Clergy]);
        }

        [Fact]
        public void AnAngryStrongFactionTurnsAndShakesTheCountry()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            NationState nation = world.Nation(world.PlayerNation);
            nation.FactionMood[(int)Faction.Workers] = 5;
            nation.FactionInfluence[(int)Faction.Workers] = 90;
            int stabilityBefore = nation.Stability;
            int months = simulation.Config.EconomyTicks;
            simulation.AdvanceTo(world.Tick + months, false);
            Assert.True(nation.Stability < stabilityBefore);
            // acting lets some of the anger out, so it is not a permanent spiral
            Assert.True(nation.FactionMood[(int)Faction.Workers] > 5);
        }

        [Fact]
        public void SpyOrderFromNationPickerResolvesToAForeignControlledProvince()
        {
            Simulation sim = SimFixture.NewSimulation();
            WorldState world = sim.World;
            NationState actor = world.Nation(world.PlayerNation);
            NationState target = System.Array.Find(world.Nations, n => n != null && n.Id != 0 && n.Id != actor.Id && n.CapitalProvince >= 0);
            Assert.NotNull(target);
            actor.Treasury = 100;
            Assert.True(sim.Apply(new SimCommand(CommandType.RunSpyMission, actor.Id, world.Tick,
                target.Id, textId: (int)SpyMission.Incite)).Accepted);
            Assert.Equal(100 - EspionageSystem.MissionCost, actor.Treasury);
            var evt = world.Events[world.Events.Count - 1];
            Assert.Equal(target.Id, evt.Target);
            Assert.Equal(target.CapitalProvince, evt.ProvinceId);
            Assert.Equal((int)SpyMission.Incite, evt.Value);
        }

        [Fact]
        public void ProfilingHasASlotForFactions()
        {
            Assert.Equal(Simulation.ProfileNames.Length, Simulation.ProfileMs.Length);
            Assert.Equal("factions", Simulation.ProfileNames[16]);
        }

        [Fact]
        public void ACyberOperationCostsMoneyAndEitherHurtsTheTargetOrIsTracedBack()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            NationState actor = world.Nation(world.PlayerNation);
            NationState target = null;
            for (int n = 1; n < world.Nations.Length; n++)
                if (n != actor.Id && world.Nations[n] != null) { target = world.Nations[n]; break; }
            Assert.NotNull(target);
            actor.Treasury = 500;
            int before = actor.Treasury;
            target.Treasury = 200;

            simulation.Apply(new SimCommand(CommandType.CyberAttack, actor.Id, world.Tick, target.Id, textId: (int)CyberTarget.Stability));
            Assert.Equal(before - CyberSystem.Cost, actor.Treasury);
            // one of the two outcomes has to have happened, and the event log says which
            bool logged = false;
            for (int i = 0; i < world.Events.Count; i++)
                if (world.Events[i].Type == GrandStrategy.Sim.Events.EventType.CyberAttack) logged = true;
            Assert.True(logged);
        }
    }
}
