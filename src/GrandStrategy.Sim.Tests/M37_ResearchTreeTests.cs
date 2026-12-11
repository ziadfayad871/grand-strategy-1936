using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Science;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M37: the wider technology tree. Every technology carries Arabic words for the Arabic screen, the
    /// civilian chain buys research points, and the council is the one reward that lands in more than one field.</summary>
    public class M37_ResearchTreeTests
    {
        [Fact]
        public void EveryTechnologyIsNamedAndExplainedInArabic()
        {
            for (int i = 0; i < Techs.All.Length; i++)
            {
                TechDefinition tech = Techs.All[i];
                Assert.False(string.IsNullOrWhiteSpace(tech.NameArabic));
                Assert.False(string.IsNullOrWhiteSpace(tech.EffectArabic));
                Assert.False(string.IsNullOrWhiteSpace(tech.CategoryArabic));
                Assert.DoesNotMatch("[A-Za-z]", tech.NameArabic);
                Assert.DoesNotMatch("[A-Za-z]", tech.CategoryArabic);
            }
        }

        [Fact]
        public void TheTreeCoversCivilianEconomicAndMilitaryFields()
        {
            Assert.Contains(Techs.All, t => t.Category == "Civilian");
            Assert.Contains(Techs.All, t => t.Category == "Industry");
            Assert.Contains(Techs.All, t => t.Category == "Army");
            Assert.Contains(Techs.All, t => t.Category == "Air");
            Assert.Contains(Techs.All, t => t.Category == "Navy");
            Assert.True(Techs.All.Length >= 12);
        }

        [Fact]
        public void SchoolsThenUniversitiesBuyResearchPointsAMonth()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 61);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int basePoints = ResearchSystem.PointsPerMonth(world, player.Id);

            player.Techs.Add(Techs.PublicSchools);
            Assert.Equal(basePoints + 1, ResearchSystem.PointsPerMonth(world, player.Id));

            player.Techs.Add(Techs.Universities);
            Assert.Equal(basePoints + 3, ResearchSystem.PointsPerMonth(world, player.Id));
        }

        [Fact]
        public void TheResearchCouncilPaysOutInThreeFieldsAtOnce()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 62);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Techs.Add(Techs.Universities);

            int pointsBefore = ResearchSystem.PointsPerMonth(world, player.Id);
            double incomeBefore = ResearchSystem.IncomeMultiplier(world, player.Id);
            double armyBefore = ResearchSystem.ArmyMultiplier(world, player.Id);

            player.Techs.Add(Techs.ResearchCouncil);

            Assert.Equal(pointsBefore + 2, ResearchSystem.PointsPerMonth(world, player.Id));
            Assert.Equal(incomeBefore + 0.05, ResearchSystem.IncomeMultiplier(world, player.Id), 3);
            Assert.Equal(armyBefore + 0.04, ResearchSystem.ArmyMultiplier(world, player.Id), 3);
        }

        [Fact]
        public void NavalDoctrineIsWorthSomethingInTheFight()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 63);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            Assert.Equal(1.0, ResearchSystem.NavyMultiplier(world, player.Id), 3);
            player.Techs.Add(Techs.NavalDoctrine);
            Assert.Equal(1.06, ResearchSystem.NavyMultiplier(world, player.Id), 3);
        }

        [Fact]
        public void AProjectCannotStartBeforeTheTechnologyItNeeds()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 64);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            TechDefinition council = Techs.Get(Techs.ResearchCouncil);
            Assert.False(ResearchSystem.CanStart(player, council));
            player.Techs.Add(Techs.PublicSchools);
            player.Techs.Add(Techs.Universities);
            Assert.True(ResearchSystem.CanStart(player, council));
        }
    }
}
