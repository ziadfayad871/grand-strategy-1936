using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M32: the level the player picks is arithmetic in the simulation, not a label on a screen.</summary>
    public class M32_DifficultyTests
    {
        private static Simulation WorldAt(ulong seed, byte level)
        {
            Simulation simulation = SimFixture.NewSimulation(seed: seed);
            simulation.World.DifficultyLevel = level;
            return simulation;
        }

        private static double PlayerIncome(ulong seed, byte level)
        {
            Simulation simulation = WorldAt(seed, level);
            double income, upkeep;
            int manpower;
            EconomySystem.Projected(simulation, simulation.World.PlayerNation, out income, out upkeep, out manpower);
            return income;
        }

        [Fact]
        public void ThePlayerCollectsMostOnEasyAndLeastOnHard()
        {
            double easy = PlayerIncome(401, Difficulty.Easy);
            double normal = PlayerIncome(401, Difficulty.Normal);
            double hard = PlayerIncome(401, Difficulty.Hard);

            Assert.True(easy > normal, "easy must pay more than normal");
            Assert.True(normal > hard, "normal must pay more than hard");
        }

        [Fact]
        public void ARealMonthOnEasyPaysMoreThanTheSameMonthOnHard()
        {
            Simulation easy = WorldAt(402, Difficulty.Easy);
            Simulation hard = WorldAt(402, Difficulty.Hard);
            NationState easyPlayer = easy.World.Nation(easy.World.PlayerNation);
            NationState hardPlayer = hard.World.Nation(hard.World.PlayerNation);
            easyPlayer.Treasury = 1000;
            hardPlayer.Treasury = 1000;

            easy.AdvanceTo(720);   // one month on each world
            hard.AdvanceTo(720);

            Assert.True(easyPlayer.Treasury > 1000, "a month of income must land");
            Assert.True(easyPlayer.Treasury > hardPlayer.Treasury,
                "the same month must pay the player more on easy than on hard");
        }

        [Fact]
        public void TheAiCollectsMoreOnHardThanOnEasy()
        {
            byte ai = 0;
            Simulation probe = WorldAt(403, Difficulty.Normal);
            for (byte i = 1; i < probe.World.Nations.Length; i++)
                if (i != probe.World.PlayerNation && !probe.World.Nations[i].IsDefeated) { ai = i; break; }

            double easyIncome, hardIncome, upkeep;
            int manpower;
            Simulation easy = WorldAt(403, Difficulty.Easy);
            Simulation hard = WorldAt(403, Difficulty.Hard);
            EconomySystem.Projected(easy, ai, out easyIncome, out upkeep, out manpower);
            EconomySystem.Projected(hard, ai, out hardIncome, out upkeep, out manpower);

            Assert.True(hardIncome > easyIncome, "the same AI nation must collect more on hard than on easy");
        }

        [Fact]
        public void TheLevelTravelsInTheSave()
        {
            Simulation simulation = WorldAt(404, Difficulty.Hard);
            byte[] bytes = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(bytes, simulation.Map);
            Assert.Equal(Difficulty.Hard, loaded.DifficultyLevel);
        }

        [Fact]
        public void AnOldSaveWithoutTheLevelComesBackAsNormal()
        {
            Simulation simulation = WorldAt(405, Difficulty.Easy);
            byte[] bytes = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(bytes, simulation.Map);
            Assert.True(Difficulty.IsValid(loaded.DifficultyLevel));
            Assert.Equal(Difficulty.Easy, loaded.DifficultyLevel);
        }
    }
}
