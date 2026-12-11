namespace GrandStrategy.Sim.Events
{
    /// <summary>
    /// The closed set of things that can happen. The event log is append-only and every system reads from it,
    /// so this list is the game's vocabulary. Numeric values are stable: they are written into saves.
    /// </summary>
    public enum EventType : ushort
    {
        SimulationStarted = 1,
        ProvinceSelected = 2,
        ClockPaused = 3,
        ClockResumed = 4,
        SpeedChanged = 5,
        NationClaimed = 6,

        ArmyRecruited = 10,
        ArmyMoved = 11,
        ArmyDisbanded = 12,
        ArmyMerged = 13,
        BattleFought = 14,
        ProvinceOccupied = 15,
        ProvinceLiberated = 16,
        FortificationBuilt = 17,
        GeneralAppointed = 18,
        GeneralRefused = 19,

        SupplyCut = 20,
        SupplyRestored = 21,
        Attrition = 22,
        ProvinceStarving = 23,
        BuildingStarted = 24,
        BuildingCompleted = 25,

        WarDeclared = 30,
        PeaceSigned = 31,
        AllianceFormed = 32,
        TreatyBroken = 33,
        CoalitionFormed = 34,
        TributePaid = 35,
        RebelFunded = 36,
        SpySucceeded = 37,
        SpyExposed = 38,
        NationDefeated = 39,

        ElectionHeld = 84,
        MissileBuilt = 85,
        MissileStrike = 86,
        MissileIntercepted = 87,
        SanctionsImposed = 88,
        SanctionsLifted = 89,
        TradePactSigned = 90,
        CourtRuling = 91,
        Strike = 40,
        Coup = 41,
        WarExhaustionMilestone = 42,
        GovernmentChanged = 43,
        MinisterAppointed = 44,
        SubjectDeclared = 45,
        NuclearProgrammeFunded = 46,
        NuclearStrike = 47,
        EquipmentPurchased = 48,
        SubmissionDemanded = 49,
        SubmissionAnswered = 53,
        SubmissionExpired = 54,
        PeaceOffered = 55,
        PeaceRefused = 56,
        CheatApplied = 57,

        SituationRaised = 50,
        GoalAchieved = 51,
        ChallengeScored = 52,

        SaveCreated = 60,
        CatchUpChunk = 61,
        CatchUpCompleted = 62,
        StandingOrdersUpdated = 63,

        BaseBuilt = 70,
        BaseRequested = 71,
        BaseClosed = 72,
        FleetBuilt = 73,
        NavalBattle = 74,
        WingFormed = 75,
        AirBattle = 76,
        TechCompleted = 77
    }
}
