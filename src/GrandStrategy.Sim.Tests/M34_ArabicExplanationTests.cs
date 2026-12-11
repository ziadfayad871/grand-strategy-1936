using System.Collections.Generic;
using System.IO;
using System.Text;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M34: the "why did it attack me" screen is written in Arabic by the simulation itself, so the
    /// Arabic interface never has to translate an English sentence after the fact.</summary>
    public class M34_ArabicExplanationTests
    {
        private static bool HasArabic(string text)
        {
            if (string.IsNullOrEmpty(text)) return false;
            for (int i = 0; i < text.Length; i++) if (text[i] >= '\u0600' && text[i] <= '\u06FF') return true;
            return false;
        }

        private static bool HasLatin(string text)
        {
            if (string.IsNullOrEmpty(text)) return false;
            for (int i = 0; i < text.Length; i++)
            {
                char c = text[i];
                if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')) return true;
            }
            return false;
        }

        private static DecisionRecord FindOne(Simulation simulation)
        {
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
                for (int i = world.Decisions.Count - 1; i >= 0; i--)
                {
                    DecisionRecord candidate = world.Decisions.All[i];
                    if (candidate.TargetNation != 0 && candidate.TargetNation != candidate.Nation) return candidate;
                }
            }
            return null;
        }

        [Fact]
        public void TheExplanationIsWrittenInArabicWithNoEnglishLeft()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 21);
            DecisionRecord record = FindOne(simulation);
            Assert.NotNull(record);

            Explanation explanation = ExplanationPanel.Explain(simulation.World, record.Nation, record.TargetNation, record.Action);
            Assert.NotNull(explanation);

            Assert.True(HasArabic(explanation.SummaryArabic), "the Arabic summary has no Arabic in it");
            Assert.False(HasLatin(explanation.SummaryArabic), "the Arabic summary still carries English: " + explanation.SummaryArabic);
            Assert.True(HasArabic(explanation.ActionLabelArabic));
            Assert.False(HasLatin(explanation.ActionLabelArabic));
            Assert.NotEmpty(explanation.CounterfactualsArabic);
            for (int i = 0; i < explanation.CounterfactualsArabic.Count; i++)
                Assert.False(HasLatin(explanation.CounterfactualsArabic[i]), "counterfactual still English: " + explanation.CounterfactualsArabic[i]);
            for (int i = 0; i < explanation.Factors.Count; i++)
            {
                Assert.True(HasArabic(explanation.Factors[i].LabelArabic));
                Assert.False(HasLatin(explanation.Factors[i].LabelArabic));
            }
            for (int i = 0; i < explanation.Alternatives.Count; i++)
                Assert.False(HasLatin(explanation.Alternatives[i].LabelArabic));
        }

        /// <summary>Writes the Arabic panel the simulation produced, so the browser harness can replay the real text
        /// instead of a hand-written copy. Runs with the other tests; the file is only a fixture.</summary>
        [Fact]
        public void DumpsTheArabicPanelForTheBrowserFixture()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 21);
            DecisionRecord record = FindOne(simulation);
            if (record == null) return;
            Explanation explanation = ExplanationPanel.Explain(simulation.World, record.Nation, record.TargetNation, record.Action);
            if (explanation == null) return;

            StringBuilder json = new StringBuilder();
            json.Append("{\"summaryArabic\":").Append(Quote(explanation.SummaryArabic));
            json.Append(",\"actionArabic\":").Append(Quote(explanation.ActionLabelArabic));
            json.Append(",\"counterfactualsArabic\":[");
            for (int i = 0; i < explanation.CounterfactualsArabic.Count; i++)
            {
                if (i > 0) json.Append(',');
                json.Append(Quote(explanation.CounterfactualsArabic[i]));
            }
            json.Append("],\"factorsArabic\":[");
            for (int i = 0; i < explanation.Factors.Count; i++)
            {
                if (i > 0) json.Append(',');
                json.Append(Quote(explanation.Factors[i].LabelArabic));
            }
            json.Append("],\"alternativesArabic\":[");
            for (int i = 0; i < explanation.Alternatives.Count; i++)
            {
                if (i > 0) json.Append(',');
                json.Append(Quote(explanation.Alternatives[i].LabelArabic));
            }
            json.Append("]}");
            File.WriteAllText(Path.Combine(Path.GetTempPath(), "why-ar.json"), json.ToString());
        }

        private static string Quote(string text)
        {
            if (text == null) return "null";
            StringBuilder builder = new StringBuilder("\"");
            for (int i = 0; i < text.Length; i++)
            {
                char c = text[i];
                if (c == '"' || c == '\\') builder.Append('\\').Append(c);
                else if (c == '\n') builder.Append("\\n");
                else if (c < ' ') builder.Append(' ');
                else builder.Append(c);
            }
            return builder.Append('"').ToString();
        }
    }
}
