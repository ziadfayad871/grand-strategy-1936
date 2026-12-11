using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Challenges
{
    /// <summary>
    /// A result a player can compare: the same start, the same seed, and what each player made of it.
    /// </summary>
    public sealed class ChallengeResult
    {
        public string Player = "";
        public ulong Seed;
        public byte Nation;
        public int Provinces;
        public long Population;
        public int Treasury;
        public long SurvivedTicks;
        public bool Survived;
        public int Score;

        public string ToLine()
        {
            return Player + ": " + Score + " (" + Provinces + " provinces, " + Population + "k people, survived " + SurvivedTicks + " ticks)";
        }
    }

    /// <summary>
    /// Same-start challenges and the daily challenge. The seed of a daily challenge is the date itself, so every
    /// player who opens it that day plays the same world, and the leaderboard compares like with like.
    /// </summary>
    public static class ChallengeMode
    {
        public const ulong DailySalt = 0x5DEECE66DUL;

        public static ulong DailySeed(int year, int month, int day)
        {
            ulong raw = (ulong)(year * 10000 + month * 100 + day);
            DeterministicRandom rng = new DeterministicRandom(raw ^ DailySalt);
            return rng.NextULong();
        }

        public static ChallengeResult Score(WorldState world, string player)
        {
            NationState nation = world.Nation(world.PlayerNation);
            ChallengeResult result = new ChallengeResult
            {
                Player = player,
                Seed = world.Seed,
                Nation = world.PlayerNation,
                Provinces = world.CountControlledBy(world.PlayerNation),
                Population = world.TotalPopulationOf(world.PlayerNation),
                Treasury = nation != null ? nation.Treasury : 0,
                SurvivedTicks = world.Tick,
                Survived = nation != null && !nation.IsDefeated
            };
            int score = result.Provinces * 10 + (int)(result.Population / 100) + result.Treasury / 10;
            if (!result.Survived) score = score / 3;
            result.Score = score;
            return result;
        }

        public static List<ChallengeResult> Leaderboard(IEnumerable<ChallengeResult> results)
        {
            List<ChallengeResult> list = new List<ChallengeResult>(results);
            list.Sort((a, b) => b.Score.CompareTo(a.Score));
            return list;
        }
    }
}
