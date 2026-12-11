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
            // the panel exists for the war case, so put the world in it and give the AI time to act on it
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
            for (int attempt = 0; attempt < 6; attempt++)
            {
                simulation.AdvanceTo(world.Tick + 400, false);
                DecisionRecord found = LatestAgainstAnotherNation(simulation);
                if (found != null) return found;
            }
            return null;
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
            Assert.Contains("decided", explanation.Summary);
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
        public void NumbersStayInLatinDigits()
        {
            // the client asked for an English interface, so 1936 is written 1936 and never ١٩٣٦
            Assert.Equal("1936", ArabicText.Digits(1936));
            Assert.Equal("+42", ArabicText.Signed(42));
            Assert.Equal("-18", ArabicText.Signed(-18));
            Assert.Contains("3", ArabicText.Duration(3));
        }
    }
}
