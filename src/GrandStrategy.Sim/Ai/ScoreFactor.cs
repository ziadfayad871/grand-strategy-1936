namespace GrandStrategy.Sim.Ai
{
    /// <summary>
    /// The named quantities a score is built from. Stored as ids so the log stays compact and the Arabic
    /// wording lives in one place; an explanation can only ever name a factor that was actually computed.
    /// </summary>
    public enum ScoreFactor : byte
    {
        None = 0,
        ForceBalance = 1,
        ProvinceWealth = 2,
        NoAlly = 3,
        BorderPressure = 4,
        Revenge = 5,
        TradeValue = 6,
        Caution = 7,
        SupplyRisk = 8,
        CoalitionRisk = 9,
        WarExhaustion = 10,
        EnemyWeakness = 11,
        Distance = 12,
        Fortification = 13,
        Reputation = 14,
        Treasury = 15,
        Manpower = 16,
        AllySupport = 17,
        BetrayalMemory = 18,
        GoalAlignment = 19,
        Aggression = 20,
        WorkerDiscontent = 21
    }
}
