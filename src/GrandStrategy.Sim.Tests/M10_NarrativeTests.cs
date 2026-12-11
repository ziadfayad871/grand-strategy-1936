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
            Assert.Contains("\u0661\u0669\u0663\u0666", book); // 1936 in Arabic-Indic digits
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
