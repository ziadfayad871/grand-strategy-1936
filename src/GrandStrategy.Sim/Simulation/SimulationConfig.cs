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
        public int MinProvincePopulation = 5;        // real data can go lower; a desert province still has people
        public int MaxProvincePopulation = 400000;   // real data can go far higher; the largest admin-1 units
                                                     // (a whole Indian state, for instance) must not be clamped
        public int StartingTreasury = 120;
        public int StartingManpower = 60;
        public int StartingArmyStrength = 6;             // thousands of men
        public int StartingArmyPerProvinces = 12;        // one extra thousand per this many provinces
        public int RecruitCostPerThousand = 4;           // treasury for one thousand men, so the size he picks sets the bill
        public int MaxRecruitPerOrder = 200;             // thousands in one order: a ceiling a typo cannot pass

        // --- clock ----------------------------------------------------------
        public int TicksPerDay = 24;                     // one tick is one in-game hour
        public int SupplyRecalcTicks = 6;
        public int EconomyTicks = 720;                   // a month of 30 days
        public int AiDecisionTicks = 24;                 // every nation re-scores its options once a day
        public int SituationCheckTicks = 48;
        public int ResistanceIntervalTicks = 6;
        public double FoodSelfSufficiency = 0.8;      // a province without a farm feeds four fifths of its people
        public double WaterSelfSufficiency = 0.85;
        public int PeoplePerWeaponsUnit = 2000;
        public double GoodsPerWealth = 0.12;
        public double WeaponsPerThousandPeople = 0.05;
        public int PeoplePerFoodUnit = 900;
        public int PeoplePerWaterUnit = 1200;
        /// <summary>How many people one unit of goods a month serves. The same ration the water system uses, set
        /// tighter because clothes and tools are wanted more often than a dam's water.</summary>
        public int PeoplePerGoodsUnit = 600;
        public int ShortageUnrest = 4;
        public double GoodsValuePerUnit = 1.2;
        public int BuildMonthsToComplete = 100;
        public int AutoBuildReserve = 60;         // local resistance fights four times a day, not every tick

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
        public int FuelPerProvince = 25;                 // a full tank is four provinces
        public int FuelRefillPerTick = 1;                // standing on your own ground fills the tank back up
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
