using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M19: the cabinet is paid for, its competence changes a number the simulation computes, and it
    /// survives a save.</summary>
    public class M19_MinistryTests
    {
        [Fact]
        public void ANewCabinetStartsWithFourPosts()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 41);
            NationState nation = simulation.World.Nation(simulation.World.PlayerNation);
            Assert.Equal(Ministries.Count, nation.Ministers.Length);
            for (int i = 0; i < nation.Ministers.Length; i++)
            {
                Assert.NotNull(nation.Ministers[i]);
                Assert.InRange(nation.Ministers[i].Competence, (byte)0, (byte)100);
            }
        }

        [Fact]
        public void AppointingAMinisterCostsTreasuryAndReplacesThePost()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 42);
            NationState nation = simulation.World.Nation(simulation.World.PlayerNation);
            nation.Treasury = 300;
            nation.Ministers[(int)Portfolio.Finance] = new Minister(10, 10);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.AppointMinister,
                nation.Id, simulation.World.Tick, 0, -1, -1, (int)Portfolio.Finance));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(300 - Ministries.AppointCost, nation.Treasury);
            Assert.True(nation.Ministers[(int)Portfolio.Finance].Competence >= 20);
        }

        [Fact]
        public void WithoutMoneyNobodyIsAppointed()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 43);
            NationState nation = simulation.World.Nation(simulation.World.PlayerNation);
            nation.Treasury = Ministries.AppointCost - 1;
            Minister before = nation.Ministers[(int)Portfolio.Defence];

            CommandResult result = simulation.Apply(new SimCommand(CommandType.AppointMinister,
                nation.Id, simulation.World.Tick, 0, -1, -1, (int)Portfolio.Defence));

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Same(before, nation.Ministers[(int)Portfolio.Defence]);
        }

        [Fact]
        public void ACompetentFinanceMinisterMultipliesTheTax()
        {
            Assert.True(Ministries.CompetenceMultiplier(100) > 1.2);
            Assert.Equal(1.0, Ministries.CompetenceMultiplier(50), 3);
            Assert.True(Ministries.CompetenceMultiplier(0) < 0.8);
        }

        [Fact]
        public void TheCabinetSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 44);
            NationState nation = simulation.World.Nation(simulation.World.PlayerNation);
            nation.Ministers[(int)Portfolio.Foreign] = new Minister(77, 66);

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Equal(77, loaded.Nation(nation.Id).Ministers[(int)Portfolio.Foreign].Competence);
            Assert.Equal(66, loaded.Nation(nation.Id).Ministers[(int)Portfolio.Foreign].Loyalty);
        }
    }
}
