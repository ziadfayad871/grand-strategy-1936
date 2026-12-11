using System.Collections.Generic;
using GrandStrategy.Sim.Challenges;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Scenarios;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M7: custom scenarios that survive a share link, and the daily challenge.</summary>
    public class M7_ScenarioChallengeTests
    {
        [Fact]
        public void AScenarioSurvivesTheShareLink()
        {
            ScenarioDefinition definition = new ScenarioDefinition { Name = "حرب 1936", Era = "1936", Seed = 4242, PlayerNation = 3 };
            definition.Overrides.Add(new ScenarioProvinceOverride { ProvinceId = 12, Owner = 4 });
            definition.Overrides.Add(new ScenarioProvinceOverride { ProvinceId = 900, Owner = 7 });
            definition.HumanNations.Add(3);
            definition.HumanNations.Add(9);

            string code = ScenarioCodec.Encode(definition);
            ScenarioDefinition decoded = ScenarioCodec.Decode(code);

            Assert.NotNull(decoded);
            Assert.Equal(definition.Name, decoded.Name);
            Assert.Equal(definition.Era, decoded.Era);
            Assert.Equal(definition.Seed, decoded.Seed);
            Assert.Equal(definition.PlayerNation, decoded.PlayerNation);
            Assert.Equal(definition.Overrides.Count, decoded.Overrides.Count);
            Assert.Equal(12, decoded.Overrides[0].ProvinceId);
            Assert.Equal((byte)4, decoded.Overrides[0].Owner);
            Assert.Equal(2, decoded.HumanNations.Count);
        }

        [Fact]
        public void TheShareLinkCarriesTheScenario()
        {
            ScenarioDefinition definition = new ScenarioDefinition { Name = "test", Seed = 9, PlayerNation = 2 };
            string link = ScenarioCodec.ShareLink("https://example.test/s", definition);
            Assert.StartsWith("https://example.test/s", link);
            Assert.True(link.Length > "https://example.test/s".Length);
        }

        [Fact]
        public void TheDailyChallengeIsTheSameForEveryoneOnTheSameDay()
        {
            ulong first = ChallengeMode.DailySeed(1936, 12, 11);
            ulong second = ChallengeMode.DailySeed(1936, 12, 11);
            ulong otherDay = ChallengeMode.DailySeed(1936, 12, 12);
            Assert.Equal(first, second);
            Assert.NotEqual(first, otherDay);
        }

        [Fact]
        public void ScoringAndTheLeaderboardUseTheWorld()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 3);
            WorldState world = simulation.World;

            ChallengeResult result = ChallengeMode.Score(world, "ziad");
            Assert.Equal("ziad", result.Player);
            Assert.True(result.Provinces > 0);
            Assert.True(result.Survived);
            Assert.True(result.Score > 0);

            ChallengeResult beaten = new ChallengeResult { Player = "other", Score = result.Score - 1 };
            List<ChallengeResult> board = ChallengeMode.Leaderboard(new[] { beaten, result });
            Assert.Equal("ziad", board[0].Player);
        }
    }
}
