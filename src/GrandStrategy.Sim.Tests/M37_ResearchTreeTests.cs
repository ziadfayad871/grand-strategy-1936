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

namespace GrandStrategy.Sim.Tests
{
    using GrandStrategy.Sim.Commands;
    using GrandStrategy.Sim.Politics;

    /// <summary>M39: the vote can be called early. It costs the turnout money, it unsettles the country, and a
    /// government with no elections cannot call one at all.</summary>
    public class M39_ElectionTests
    {
        [Fact]
        public void ARepublicCanCallTheVoteEarlyAndPaysForIt()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 81);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Government = Government.Republic;
            player.Treasury = 500;
            player.Stability = 70;
            long before = player.NextElectionTick;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.CallElection, player.Id, 0, 0, -1, -1, 0, 0));

            Assert.True(result.Accepted);
            Assert.Equal(500 - ElectionSystem.TurnoutCost, player.Treasury);
            Assert.NotEqual(before, player.NextElectionTick);
            // the early call costs 2 of stability, then the vote itself moves it: the ruling party kept its place
            Assert.Equal(71, player.Stability);
        }

        [Fact]
        public void AMonarchyCannotCallAnElection()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 82);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Government = Government.Monarchy;
            player.Treasury = 500;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.CallElection, player.Id, 0, 0, -1, -1, 0, 0));

            Assert.False(result.Accepted);
            Assert.Equal(500, player.Treasury);
        }
    }
}
