namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// The console's vocabulary: one number per cheat, and the player types the amount. Nothing here is a fixed
    /// prize, so every entry carries a value and a ceiling that keeps the numbers sane.
    /// </summary>
    public static class Cheats
    {
        public const int Money = 1;        // adds treasury
        public const int Manpower = 2;     // adds manpower
        public const int Stability = 3;    // sets stability, 0..100
        public const int FinishBuilds = 4; // completes the builds in this many of your provinces

        public const int Count = 4;

        public const int MaxMoney = 100000;
        // the player types men, not thousands: 50000 means fifty thousand men, and the ceiling is ten million
        public const int MaxManpower = 10000000;

        public static readonly string[] Names =
        {
            "Add to the treasury", "Add manpower", "Set stability", "Finish construction in some provinces"
        };

        public static readonly string[] NamesArabic =
        {
            "أضف للخزانة", "أضف قوى بشرية", "اضبط الاستقرار", "أكمل البناء في ولايات"
        };

        public static readonly string[] Hints =
        {
            "Enter the amount you want", "Enter the number of men", "from 0 to 100", "Pick how many provinces"
        };

        public static readonly string[] HintArabic =
        {
            "اكتب المبلغ اللي عايزه", "اكتب عدد الجنود", "من 0 لـ 100", "اختار عدد الولايات"
        };

        public static bool IsValid(int cheat) { return cheat >= 1 && cheat <= Count; }

        public static string NameOf(int cheat) { return IsValid(cheat) ? Names[cheat - 1] : "?"; }

        public static string NameArabicOf(int cheat) { return IsValid(cheat) ? NamesArabic[cheat - 1] : "?"; }

        public static string HintOf(int cheat) { return IsValid(cheat) ? Hints[cheat - 1] : ""; }

        public static string HintArabicOf(int cheat) { return IsValid(cheat) ? HintArabic[cheat - 1] : ""; }

        /// <summary>Refuses a value that would do nothing or go past the ceiling, so a typo cannot quietly
        /// change the world in a way the player did not ask for.</summary>
        public static bool ValueValid(int cheat, int value)
        {
            if (!IsValid(cheat)) return false;
            switch (cheat)
            {
                case Money: return value > 0 && value <= MaxMoney;
                case Manpower: return value > 0 && value <= MaxManpower;
                case Stability: return value >= 0 && value <= 100;
                case FinishBuilds: return value > 0;
                default: return false;
            }
        }
    }
}
