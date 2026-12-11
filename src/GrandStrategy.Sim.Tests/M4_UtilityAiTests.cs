using System.Collections.Generic;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M4: utility AI for every nation, with the full decision log persisted.</summary>
    public class M4_UtilityAiTests
    {
        [Fact]
        public void EveryAiNationScoresItsOptions_AndRecordsThem()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            simulation.AdvanceTo(48, false);

            int nationsWithDecisions = 0;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                if (i == world.PlayerNation) continue;
                List<DecisionRecord> decisions = world.Decisions.ForNation((byte)i);
                if (decisions.Count == 0) continue;
                nationsWithDecisions++;
                DecisionRecord record = decisions[decisions.Count - 1];
                Assert.True(record.Factors.Length > 0, "a decision without factors cannot be explained");
                Assert.True(record.Alternatives.Length > 1, "the AI must have weighed alternatives");
                Assert.InRange(record.WeightAggression, 0.0, 1.0);
                Assert.InRange(record.WeightCaution, 0.0, 1.0);
                Assert.InRange(record.WeightTrade, 0.0, 1.0);
                Assert.InRange(record.WeightRevenge, 0.0, 1.0);
            }
            Assert.True(nationsWithDecisions > 40, "expected decisions from most AI nations, got " + nationsWithDecisions);
        }

        [Fact]
        public void ThePlayerNationIsNotDrivenByTheAi()
        {
            Simulation simulation = SimFixture.NewSimulation();
            simulation.AdvanceTo(48, false);
            Assert.Empty(simulation.World.Decisions.ForNation(simulation.World.PlayerNation));
        }

        [Fact]
        public void TheSameSeedGivesTheSameDecisions()
        {
            Simulation first = SimFixture.NewSimulation(seed: 31337);
            Simulation second = SimFixture.NewSimulation(seed: 31337);
            first.AdvanceTo(400, false);
            second.AdvanceTo(400, false);
            Assert.Equal(first.Save(), second.Save());
            Assert.Equal(first.World.Decisions.Count, second.World.Decisions.Count);
        }

        [Fact]
        public void TheDecisionLogSurvivesSaveAndLoad()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 8);
            simulation.AdvanceTo(200, false);
            int before = simulation.World.Decisions.Count;
            Simulation loaded = Simulation.Load(simulation.Save(), SimFixture.Map, new SimulationConfig());
            Assert.Equal(before, loaded.World.Decisions.Count);
            DecisionRecord original = simulation.World.Decisions.All[before - 1];
            DecisionRecord copy = loaded.World.Decisions.All[before - 1];
            Assert.Equal(original.Nation, copy.Nation);
            Assert.Equal(original.Action, copy.Action);
            Assert.Equal(original.Factors.Length, copy.Factors.Length);
            Assert.Equal(original.Score, copy.Score, 3);
        }
    }
}
