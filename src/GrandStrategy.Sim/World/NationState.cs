using System.Collections.Generic;

namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// A nation at runtime. Weights and treasury change the decisions it takes; reputation is the world's memory
    /// of what it did to others, and it is what makes a betrayer treated as a betrayer for the rest of the campaign.
    /// </summary>
    public sealed class NationState
    {
        public byte Id;
        public string Tag;
        public string Name;
        public string NameArabic;
        public int CapitalProvince;
        public int Treasury;
        public int Food;
        public int Water;
        public int Goods;
        public int Weapons;
        public int TradeIncome;   // what the chokepoints paid (or cost) this month, for the top bar
        public bool AutoBuild;
        public int AutoBuildReserve = 60;   // the treasury the machine will never spend below
        public bool AutoArmy;
        public int Manpower;          // thousands available
        public byte Stability;        // 0..100
        // the four factions behind the government: how they feel, and how much weight each carries
        public byte[] FactionMood = { 55, 55, 55, 55 };
        public byte[] FactionInfluence = { 40, 40, 40, 40 };
        public byte WarExhaustion;    // 0..100
        public byte TaxRate;          // 0..100, percent
        public byte EducationSpend = GrandStrategy.Sim.World.Society.DefaultSpend;   // percent of the budget
        public byte HealthSpend = GrandStrategy.Sim.World.Society.DefaultSpend;
        public byte InterestRate = GrandStrategy.Sim.Economy.CentralBank.NeutralRate;  // the central bank's lever
        public byte TariffRate = GrandStrategy.Sim.Economy.Customs.DefaultTariff;      // what the ports charge
        public int Inflation;         // 0..40, percent: what prices did over the year
        /// <summary>The last twelve monthly inflation readings, oldest first: what the bank screen draws.</summary>
        public List<int> InflationHistory = new List<int>();
        public Government Government;  // the form of government, see Governments for what it changes

        // the parliament: who holds the most seats, how the seats split, and when the next election is due
        public int MissilesShort;
        public int MissilesLong;

        public byte RulingParty;
        public byte[] PartyShare = { 40, 30, 20, 10 };
        public long NextElectionTick;
        public byte StateReligion;     // the faith most of this nation's people follow, read by ReligionSystem
        public byte NuclearProgress;   // 0..100, see Nuclear
        public bool HasWarhead;        // one finished warhead, spent by a strike
        public Minister[] Ministers = new Minister[Ministries.Count];   // finance, defence, interior, foreign
        public SubjectKind Subject = SubjectKind.Independent;   // its own nation, or under one
        public byte Overlord = Subjects.NoOverlord;             // who it answers to, 255 when nobody
        public byte PendingDemandFrom = Subjects.NoOverlord;    // a machine nation waiting for this one's answer
        public long DemandExpiresTick;                          // when an unanswered demand lapses, 0 when none
        public byte PendingPeaceFrom = Subjects.NoOverlord;      // a nation asking this one for peace
        public long PeaceExpiresTick;
        public NationWeights Weights;
        public bool IsPlayer;
        public bool IsHumanControlled;   // claimed by a person in a shared world
        public bool IsAway;              // claimed but not connected: standing orders run the nation

        /// <summary>How much this nation resents each other nation, 0..255. Raised by attacks and broken treaties,
        /// decays only by time, and read by the revenge weight. This is the durable memory behind "a betrayer
        /// is treated as a betrayer forever".</summary>
        public byte[] Grievances = new byte[256];
        public bool IsDefeated;
        public long DefeatedTick;

        // reputation: how many times this nation broke a treaty, attacked an ally, or abandoned a war
        public int TreatyBreaks;
        public int AllyBetrayals;
        public int ProvincesTaken;
        public int WarsDeclared;

        // asymmetric goal (M10): a small nation may win by surviving
        public ScenarioGoal Goal;
        public bool GoalAchieved;

        public readonly List<int> FrontTiles = new List<int>();
        public bool FrontActive;
        public List<int> ArmyIds = new List<int>();
        public List<byte> Allies = new List<byte>();
        public List<byte> AtWarWith = new List<byte>();

        public StandingOrders Standing = new StandingOrders();

        /// <summary>The technology this nation is working on, and how far along it is. 0 means nothing running.</summary>
        public byte ResearchTech;
        public int ResearchProgress;
        public List<byte> Techs = new List<byte>();

        /// <summary>True while this nation is fighting anyone at all.</summary>
        public bool IsAtWarWithAny()
        {
            return AtWarWith.Count > 0;
        }

        /// <summary>A missed payment is a broken word: it costs reputation the way a broken treaty does.</summary>
        public void ReputationLoss()
        {
            TreatyBreaks++;
        }

        public bool IsAtWarWith(byte other)
        {
            for (int i = 0; i < AtWarWith.Count; i++) if (AtWarWith[i] == other) return true;
            return false;
        }

        public bool IsAlliedWith(byte other)
        {
            for (int i = 0; i < Allies.Count; i++) if (Allies[i] == other) return true;
            return false;
        }

        /// <summary>A single number the AI can weigh: how trustworthy this nation has proved to be.</summary>
        /// <summary>How many times this government shut the papers up. Each one costs it abroad.</summary>
        public int PressMuzzles;
        public int FocusId;        // the national focus being worked on, 0 when none
        public byte FocusProgress; // 0..100
        public int FocusesDone;    // bitmask of the focuses already finished

        public double ReputationScore()
        {
            double score = 1.0 - (TreatyBreaks * 0.18 + AllyBetrayals * 0.30 + PressMuzzles * 0.06);
            return score < 0 ? 0 : score;
        }
    }

    public enum GoalKind : byte
    {
        None = 0,
        SurviveYears = 1,
        CaptureProvinces = 2,
        ControlRegion = 3,
        ReachTreasury = 4,
        BreakCoalition = 5
    }

    public readonly struct ScenarioGoal
    {
        public readonly GoalKind Kind;
        public readonly int Target;
        public readonly long DeadlineTick;

        public ScenarioGoal(GoalKind kind, int target, long deadlineTick)
        {
            Kind = kind;
            Target = target;
            DeadlineTick = deadlineTick;
        }

        public static ScenarioGoal None { get { return new ScenarioGoal(GoalKind.None, 0, -1); } }
    }

    /// <summary>
    /// What a nation keeps doing while its player is away (M9). Stored with the nation, so a returning player
    /// finds their orders still executing instead of an idle army.
    /// </summary>
    public sealed class StandingOrders
    {
        public bool Defend = true;
        public bool AttackWhenStronger = true;
        public bool RecruitWhenRich = true;
        public byte AggressionOverride = 0; // 0 means "use the nation weights"
        public int MinimumGarrison = 1;
    }
}
