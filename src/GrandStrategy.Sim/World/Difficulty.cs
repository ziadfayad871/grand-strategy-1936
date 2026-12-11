namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// The three levels a campaign can start at. Every number here is read by the real arithmetic in the economy
    /// and the AI, so a screen that shows "AI income +20%" is showing what the simulation will actually do.
    /// The level is fixed when the world is created and travels in the save.
    /// </summary>
    public static class Difficulty
    {
        public const byte Easy = 0;
        public const byte Normal = 1;
        public const byte Hard = 2;
        public const byte Count = 3;

        public static bool IsValid(byte level) { return level < Count; }

        /// <summary>What the player's own provinces collect, against the normal rate.</summary>
        public static double PlayerIncome(byte level)
        {
            if (level == Easy) return 1.25;
            if (level == Hard) return 0.80;
            return 1.0;
        }

        /// <summary>What every other nation collects. The AI is not given free money, only a share.</summary>
        public static double AiIncome(byte level)
        {
            if (level == Easy) return 0.85;
            if (level == Hard) return 1.20;
            return 1.0;
        }

        /// <summary>How eager the AI is to declare war: the score it must reach is scaled by this.</summary>
        public static double AiAggression(byte level)
        {
            if (level == Easy) return 1.25;   // a higher bar means fewer wars
            if (level == Hard) return 0.75;   // a lower bar means it attacks sooner
            return 1.0;
        }

        /// <summary>Manpower the player's provinces raise, against the normal rate.</summary>
        public static double PlayerManpower(byte level)
        {
            if (level == Easy) return 1.20;
            if (level == Hard) return 0.85;
            return 1.0;
        }

        public static double IncomeMultiplier(WorldState world, int nationId)
        {
            return nationId == world.PlayerNation ? PlayerIncome(world.DifficultyLevel) : AiIncome(world.DifficultyLevel);
        }

        public static double ManpowerMultiplier(WorldState world, int nationId)
        {
            return nationId == world.PlayerNation ? PlayerManpower(world.DifficultyLevel) : 1.0;
        }

        public static string Name(byte level)
        {
            if (level == Easy) return "Easy";
            if (level == Hard) return "Hard";
            return "Normal";
        }
    }
}
