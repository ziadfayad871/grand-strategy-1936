namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// The four blocs every parliament is split between. They are generic on purpose: the game ships no real party
    /// names, because the campaign is played on modern borders and naming a real party would be a claim about it.
    /// </summary>
    public static class Parties
    {
        public static readonly string[] Names = { "Unity", "Reform", "Order", "Labour" };
        /// <summary>The same four blocs in Arabic: the parliament screen is read in Arabic.</summary>
        public static readonly string[] Arabic = { "الوحدة", "الإصلاح", "النظام", "العمال" };

        public static int Count { get { return Names.Length; } }

        public static string NameArabicOf(int index)
        {
            return index >= 0 && index < Arabic.Length ? Arabic[index] : "-";
        }

        public static string NameOf(int index)
        {
            return index >= 0 && index < Names.Length ? Names[index] : "-";
        }

        /// <summary>What each bloc does to the treasury when it holds the government.</summary>
        public static double TaxMultiplier(int index)
        {
            switch (index)
            {
                case 1: return 1.04;   // Reform spends on the economy and collects a little better
                case 2: return 1.07;   // Order collects hardest, and the street notices
                case 3: return 0.98;   // Labour spends on people first
                default: return 1.0;
            }
        }

        /// <summary>Stability the ruling bloc adds (or costs) each month.</summary>
        public static int StabilityPerMonth(int index)
        {
            switch (index)
            {
                case 1: return 1;
                case 2: return -1;
                case 3: return 1;
                default: return 0;
            }
        }
    }
}
