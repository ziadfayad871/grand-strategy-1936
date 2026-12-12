using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Military
{
    /// <summary>
    /// A stance is a promise the player makes about how an army fights, so it has to change the fight: a defensive
    /// army holds ground better and attacks worse, an aggressive one does the opposite, a foraging one fights worse
    /// but fills its tank off its own supply line. One table, read by the battle and by the march.
    /// </summary>
    public static class StanceSystem
    {
        public static double PowerMultiplier(ArmyStance stance, bool defending)
        {
            if (stance == ArmyStance.Defensive) return defending ? 1.15 : 0.90;
            if (stance == ArmyStance.Aggressive) return defending ? 0.95 : 1.15;
            if (stance == ArmyStance.Foraging) return 0.90;
            if (stance == ArmyStance.Retreating) return 0.80;
            return 1.0;
        }

        /// <summary>A foraging army lives off the ground it stands on: it refuels outside its own country too.</summary>
        public static bool RefuelsAnywhere(ArmyStance stance)
        {
            return stance == ArmyStance.Foraging;
        }

        public static string NameArabic(ArmyStance stance)
        {
            if (stance == ArmyStance.Defensive) return "دفاعي";
            if (stance == ArmyStance.Aggressive) return "هجومي";
            if (stance == ArmyStance.Foraging) return "تمشيط";
            return "انسحاب";
        }
    }
}
