namespace GrandStrategy.Sim.World
{
    /// <summary>The console's vocabulary. One number per cheat, so the command carries the whole request.</summary>
    public static class Cheats
    {
        public const int Money = 1;
        public const int Manpower = 2;
        public const int Stability = 3;
        public const int FinishBuilds = 4;

        public const int Count = 4;

        public static readonly string[] NamesArabic =
        {
            "زوّد الخزينة ١٠٠٠", "زوّد المجنّدين ١٠٠", "الاستقرار يبقى ١٠٠", "خلّص كل البناء"
        };

        public static bool IsValid(int cheat) { return cheat >= 1 && cheat <= Count; }

        public static string NameArabicOf(int cheat)
        {
            return IsValid(cheat) ? NamesArabic[cheat - 1] : "؟";
        }
    }
}
