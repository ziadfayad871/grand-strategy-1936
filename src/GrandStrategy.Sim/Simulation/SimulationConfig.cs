namespace GrandStrategy.Sim.Engine
{
    /// <summary>
    /// Every tuning number in one place, so balance is a table and not a hunt through the code.
    /// These are game-design values; docs/balance.md explains each one.
    /// </summary>
    public sealed class SimulationConfig
    {
        // --- world creation -------------------------------------------------
        public int PopulationPerSquareDegree = 900;      // thousands of people per deg^2 of province area
        public int MinProvincePopulation = 40;
        public int MaxProvincePopulation = 9000;
        public int StartingTreasury = 120;
        public int StartingManpower = 60;
        public int StartingArmyStrength = 6;             // thousands of men
        public int StartingArmyPerProvinces = 12;        // one extra thousand per this many provinces

        // --- clock ----------------------------------------------------------
        public int TicksPerDay = 24;                     // one tick is one in-game hour
        public int SupplyRecalcTicks = 6;
        public int EconomyTicks = 720;                   // a month of 30 days
        public int AiDecisionTicks = 24;                 // every nation re-scores its options once a day
        public int SituationCheckTicks = 48;
        public int ResistanceIntervalTicks = 6;         // local resistance fights four times a day, not every tick

        // --- economy --------------------------------------------------------
        public double TaxIncomePerWealth = 0.6;
        public double ArmyUpkeepPerThousand = 0.35;
        public int MaxTreasury = 100000;

        // --- supply ---------------------------------------------------------
        public int MaxSupplyHops = 40;                   // how far supply reaches over land and sea
        public int SeaLinkDegrees = 8;                   // open-water hop between friendly coasts
        public int MaxSeaLinks = 10;
        public byte SupplyLossPerHop = 1;
        public byte CutSupplyPenalty = 35;               // morale and combat penalty when a province is cut off

        // --- movement and combat --------------------------------------------
        public int BaseMoveTicksPerProvince = 20;        // at speed 1, one province takes most of a day
        public double CombatAttackerBonus = 1.0;
        public double CombatDefenderBonus = 1.25;
        public double FortificationBonus = 0.06;         // per fortification level
        public int CombatAttritionPercent = 3;           // of the loser's strength
        public int OccupationStrengthRatioPercent = 150; // attacker must be this much stronger to take a province

        // --- AI -------------------------------------------------------------
        public int BorderProvinceSample = 6;             // provinces scored per nation per decision
        public double AggressionWarThreshold = 18;       // score needed to declare war on a neighbour
        public double PeaceThreshold = -10;

        // --- reputation and memory ------------------------------------------
        public int ReputationMemoryYears = 100;

        // --- catch-up -------------------------------------------------------
        public int CatchUpChunkTicks = 240;              // ten game days per chunk
        public int CatchUpMaxReportEvents = 40;
    }
}
