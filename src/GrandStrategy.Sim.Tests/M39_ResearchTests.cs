using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.Science;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M39: research is a project with a cost, a prerequisite and an effect that is read from the completed list.
    /// Points arrive monthly from industry and ground, machines keep their own laboratories running, and the
    /// finished work is carried by the save.
    /// </summary>
    public class M39_ResearchTests
    {
        [Fact]
        public void AProjectCostsPointsAndCompletesWhenPaid()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 901);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            Assert.Equal(0, player.ResearchTech);

            CommandResult started = simulation.Apply(new SimCommand(CommandType.StartResearch, player.Id, world.Tick, 0, -1, -1, Techs.InfantryWeapons));
            Assert.Equal(CommandOutcome.Accepted, started.Outcome);
            Assert.Equal(Techs.InfantryWeapons, player.ResearchTech);

            int points = ResearchSystem.PointsPerMonth(world, player.Id);
            Assert.True(points > 0);

            ResearchSystem.Monthly(simulation);
            Assert.Equal(points, player.ResearchProgress);
            Assert.False(ResearchSystem.Has(player, Techs.InfantryWeapons));

            for (int month = 0; month < 60 && !ResearchSystem.Has(player, Techs.InfantryWeapons); month++)
                ResearchSystem.Monthly(simulation);

            Assert.True(ResearchSystem.Has(player, Techs.InfantryWeapons), "sixty months of points has to finish a 60-point technology");
            Assert.Equal(0, player.ResearchTech);
        }

        [Fact]
        public void APrerequisiteIsEnforced()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 902);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);

            CommandResult tooEarly = simulation.Apply(new SimCommand(CommandType.StartResearch, player.Id, world.Tick, 0, -1, -1, Techs.Armour));
            Assert.NotEqual(CommandOutcome.Accepted, tooEarly.Outcome);

            player.Techs.Add(Techs.InfantryWeapons);
            player.Techs.Add(Techs.ArtilleryDoctrine);
            CommandResult now = simulation.Apply(new SimCommand(CommandType.StartResearch, player.Id, world.Tick, 0, -1, -1, Techs.Armour));
            Assert.Equal(CommandOutcome.Accepted, now.Outcome);
        }

        [Fact]
        public void AFinishedTechnologyChangesTheNumbersItNames()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 903);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int provinceId = -1;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller == player.Id) { provinceId = i; break; }
            Army army = new Army { Id = 700, Nation = player.Id, ProvinceId = provinceId, Strength = 100, Morale = 80, Supply = 80 };
            double before = CombatSystem.EstimatePower(simulation, army, world.Provinces[provinceId], true);

            player.Techs.Add(Techs.InfantryWeapons);
            player.Techs.Add(Techs.ArtilleryDoctrine);
            double after = CombatSystem.EstimatePower(simulation, army, world.Provinces[provinceId], true);

            Assert.True(after > before, "two army technologies have to show up in the power estimate");
            Assert.Equal(1.14, ResearchSystem.ArmyMultiplier(world, player.Id), 3);
            Assert.Equal(1.0, ResearchSystem.IncomeMultiplier(world, player.Id), 3);

            player.Techs.Add(Techs.AssemblyLine);
            Assert.Equal(1.08, ResearchSystem.IncomeMultiplier(world, player.Id), 3);
            player.Techs.Add(Techs.Logistics);
            Assert.Equal(1, ResearchSystem.ExtraSupplyHops(world, player.Id));
        }

        [Fact]
        public void TheMachinesPickTheirOwnProjects()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 904);
            WorldState world = simulation.World;
            int running = 0;
            for (int i = 1; i < world.Nations.Length; i++)
                if (i != world.PlayerNation && world.Nations[i].ResearchTech != 0) running++;
            Assert.Equal(0, running);

            ResearchSystem.Monthly(simulation);

            int started = 0, machines = 0;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                if (i == world.PlayerNation || world.Nations[i].IsDefeated) continue;
                machines++;
                if (world.Nations[i].ResearchTech != 0) started++;
            }
            Assert.True(machines > 50, "the fixture world needs a real field of nations, found " + machines);
            Assert.Equal(machines, started);
        }

        [Fact]
        public void ResearchSurvivesASaveAndReload()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 905);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Techs.Add(Techs.AssemblyLine);
            simulation.Apply(new SimCommand(CommandType.StartResearch, player.Id, world.Tick, 0, -1, -1, Techs.Logistics));
            ResearchSystem.Monthly(simulation);
            int progress = player.ResearchProgress;

            byte[] bytes = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(bytes, simulation.Map);
            NationState reloaded = loaded.Nation(player.Id);

            Assert.True(ResearchSystem.Has(reloaded, Techs.AssemblyLine));
            Assert.Equal(Techs.Logistics, reloaded.ResearchTech);
            Assert.Equal(progress, reloaded.ResearchProgress);
        }
    }
}
