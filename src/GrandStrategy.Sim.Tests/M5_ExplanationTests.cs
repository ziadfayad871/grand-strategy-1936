using System.Collections.Generic;
using System.Linq;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M5: "why did you attack me", rendered only from the recorded scores, in Arabic.</summary>
    public class M5_ExplanationTests
    {
        private static DecisionRecord LatestAgainstAnotherNation(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = world.Decisions.Count - 1; i >= 0; i--)
            {
                DecisionRecord candidate = world.Decisions.All[i];
                if (candidate.TargetNation != 0 && candidate.TargetNation != candidate.Nation) return candidate;
            }
            return null;
        }

        private static DecisionRecord FindOne(Simulation simulation)
        {
            DecisionRecord record = LatestAgainstAnotherNation(simulation);
            if (record != null) return record;
            // force the situation the panel exists for: a neighbour goes to war with the player
            WorldState world = simulation.World;
            byte enemy = 0;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                if (i == world.PlayerNation) continue;
                enemy = (byte)i;
                break;
            }
            simulation.Apply(new SimCommand(CommandType.DeclareWar, enemy, world.Tick, world.PlayerNation));
            world.Paused = false;
            simulation.AdvanceTo(world.Tick + 2000, false);
            return LatestAgainstAnotherNation(simulation);
        }

        [Fact]
        public void TheExplanationIsBuiltFromTheRecordedDecision()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 21);
            DecisionRecord record = FindOne(simulation);
            Assert.NotNull(record);

            Explanation explanation = ExplanationPanel.Explain(simulation.World, record.Nation, record.TargetNation, record.Action);
            Assert.NotNull(explanation);
            Assert.Equal(record.Id, explanation.DecisionId);
            Assert.NotEmpty(explanation.Factors);
            Assert.NotEmpty(explanation.Alternatives);
            Assert.Contains(explanation.Alternatives, a => a.Chosen);
            Assert.False(string.IsNullOrWhiteSpace(explanation.Summary));
            Assert.Contains("قررت", explanation.Summary);
            Assert.NotEmpty(explanation.Counterfactuals);
            Assert.Equal(ArabicText.Signed(record.Score), explanation.ScoreText);
        }

        [Fact]
        public void EveryFactorNamedInThePanelWasActuallyComputed()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 22);
            DecisionRecord record = FindOne(simulation);
            Assert.NotNull(record);

            Explanation explanation = ExplanationPanel.Explain(simulation.World, record.Nation, record.TargetNation, record.Action);
            List<string> expected = record.Factors.Select(f => ExplanationPanel.FactorLabel(f.Factor)).ToList();
            List<string> actual = explanation.Factors.Select(f => f.Label).ToList();
            expected.Sort();
            actual.Sort();
            Assert.Equal(expected, actual);

            // the panel ranks factors by absolute weight, so the biggest driver is first
            for (int i = 1; i < explanation.Factors.Count; i++)
            {
                Assert.True(System.Math.Abs(explanation.Factors[i - 1].Points) >= System.Math.Abs(explanation.Factors[i].Points));
            }
        }

        [Fact]
        public void ArabicNumbersAreArabicIndic()
        {
            Assert.Equal("\u0661\u0669\u0663\u0666", ArabicText.Digits(1936));
            Assert.Equal("+\u0664\u0662", ArabicText.Signed(42));
            Assert.Equal("-\u0661\u0668", ArabicText.Signed(-18));
            Assert.Contains("\u0663", ArabicText.Duration(3));
        }
    }
}
