using System;

namespace GrandStrategy.Sim.World
{
    /// <summary>The four posts a player fills. Each one has a competence that changes a number the simulation
    /// already computes, and a loyalty that decides whether the minister stays useful.</summary>
    public enum Portfolio : byte
    {
        Finance = 0,
        Defence = 1,
        Interior = 2,
        Foreign = 3
    }

    public sealed class Minister
    {
        public byte Competence;   // 0..100
        public byte Loyalty;      // 0..100

        public Minister() { }

        public Minister(byte competence, byte loyalty)
        {
            Competence = competence;
            Loyalty = loyalty;
        }
    }

    public static class Ministries
    {
        public const int AppointCost = 40;

        public static readonly string[] Arabic = { "Finance", "Defence", "Interior", "Foreign Affairs" };

        public static int Count { get { return Arabic.Length; } }

        public static bool IsValid(int portfolio)
        {
            return portfolio >= 0 && portfolio < Count;
        }

        public static string NameOf(int portfolio)
        {
            return IsValid(portfolio) ? Arabic[portfolio] : "—";
        }

        /// <summary>What the post actually changes, in the words the player reads.</summary>
        public static string Explain(Portfolio portfolio)
        {
            switch (portfolio)
            {
                case Portfolio.Finance: return "Taxes rise with the minister's competence";
                case Portfolio.Defence: return "Recruitment grows with the minister's competence";
                case Portfolio.Interior: return "Stability holds when the minister is competent";
                default: return "Anger falls faster with a competent minister";
            }
        }

        /// <summary>How much the minister's competence multiplies what the post touches: 0.75 at zero
        /// competence, 1.0 at 50, 1.25 at the top.</summary>
        public static double CompetenceMultiplier(byte competence)
        {
            return 0.75 + Math.Min(100, (int)competence) / 200.0;
        }
    }
}
