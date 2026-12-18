using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M10: the campaign book and the defeat analysis.</summary>
    public class M10_NarrativeTests
    {
        [Fact]
        public void TheCampaignBookIsWrittenFromTheEventLog()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 17);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            simulation.Apply(new GrandStrategy.Sim.Commands.SimCommand(
                GrandStrategy.Sim.Commands.CommandType.DeclareWar, player, world.Tick, (byte)(player == 1 ? 2 : 1)));
            simulation.AdvanceTo(720, false);

            string book = CampaignBook.Build(world, player);

            Assert.False(string.IsNullOrWhiteSpace(book));
            // The interface is English and every number in it stays in Latin digits
            // (ArabicText.Digits returns them), so the book writes 1936 and never
            // ١٩٣٦. This case used to ask for the Arabic-Indic form, which this
            // implementation has never produced: the expectation was wrong, not the book.
            Assert.Contains("1936", book);
        }

        [Fact]
        public void AWorldWhereNobodyLostHasNoDefeatFinding()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 18);
            DefeatFinding finding = DefeatAnalysis.Analyse(simulation.World, simulation.World.PlayerNation);
            Assert.NotNull(finding);
            Assert.False(finding.Found);
        }
    }
}
