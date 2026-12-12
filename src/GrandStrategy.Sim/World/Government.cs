using System;

namespace GrandStrategy.Sim.World
{
    /// <summary>The form of government a nation runs under. It changes two things the simulation already
    /// computes: how much tax the provinces actually deliver, and which way stability drifts each month.
    /// Changing it costs money and shakes the country, so it is a decision with a price, not a free toggle.</summary>
    public enum Government : byte
    {
        Monarchy = 0,
        Republic = 1,
        Dictatorship = 2,
        Theocracy = 3
    }

    public static class Governments
    {
        public const int ChangeCost = 120;      // treasury paid to change the form
        public const int ChangeStabilityHit = 5; // the country does not like being reshuffled

        public static readonly string[] Arabic = { "Monarchy", "Republic", "Dictatorship", "Theocracy" };

        public static int Count { get { return Arabic.Length; } }

        /// <summary>The form of government in Arabic, for the Arabic screen.</summary>
        public static string NameArabicOf(Government kind)
        {
            switch (kind)
            {
                case Government.Monarchy: return "ملكية";
                case Government.Republic: return "جمهورية";
                case Government.Dictatorship: return "ديكتاتورية";
                case Government.Theocracy: return "دينية";
                default: return "ملكية";
            }
        }

        public static bool IsValid(int kind)
        {
            return kind >= 0 && kind < Count;
        }

        public static string NameOf(Government government)
        {
            int index = (int)government;
            return index >= 0 && index < Arabic.Length ? Arabic[index] : "—";
        }

        /// <summary>What each form does to the tax the provinces deliver.</summary>
        public static double TaxMultiplier(Government government)
        {
            switch (government)
            {
                case Government.Republic: return 1.05;      // a merchant republic collects a little better
                case Government.Dictatorship: return 1.12;  // and a dictator collects best of all, at a cost
                case Government.Theocracy: return 0.95;
                default: return 1.0;                        // monarchy
            }
        }

        /// <summary>Stability the form gains (or loses) each month on its own.</summary>
        public static int StabilityPerMonth(Government government)
        {
            switch (government)
            {
                case Government.Republic: return 1;
                case Government.Dictatorship: return -1;
                case Government.Theocracy: return 1;
                default: return 0;
            }
        }

        /// <summary>One line the player can read, so the choice is not a mystery number.</summary>
        public static string Explain(Government government)
        {
            switch (government)
            {
                case Government.Republic: return "Taxes +5% · stability +1 a month";
                case Government.Dictatorship: return "Taxes +12% · stability −1 a month";
                case Government.Theocracy: return "Taxes −5% · stability +1 a month";
                default: return "Taxes unchanged · stability steady";
            }
        }
    }
}
