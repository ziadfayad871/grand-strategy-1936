namespace GrandStrategy.Sim.Commands
{
    /// <summary>
    /// Every state change in the game is one of these. Commands serialize to bytes and are the only way in:
    /// the UI, the server and the tests all speak this vocabulary, so the device and the server cannot drift.
    /// </summary>
    public enum CommandType : ushort
    {
        None = 0,

        // map and view
        SelectProvince = 1,
        ToggleSelectProvince = 2,
        ClearSelection = 3,

        // clock
        PauseClock = 10,
        ResumeClock = 11,
        SetSpeed = 12,

        // army
        RecruitArmy = 20,
        MoveArmy = 21,
        MergeArmies = 22,
        DisbandArmy = 23,
        AssignGeneral = 24,
        SetStance = 25,
        SetRoads = 118,
        CyberAttack = 119,
        BuyTanks = 26,
        BuyPlanes = 27,

        // economy and policy
        SetTaxRate = 30,
        BuildFortification = 31,
        BuildBuilding = 32,
        ToggleAutomation = 33,
        SetGovernment = 34,
        AppointMinister = 35,
        BatchBuild = 36,
        FundNuclearProgramme = 37,
        NuclearStrike = 38,
        AcceptSubmission = 39,
        RefuseSubmission = 48,
        RefusePeace = 49,

        // diplomacy
        DeclareWar = 40,
        OfferPeace = 41,
        AcceptPeace = 42,
        ProposeAlliance = 43,
        AcceptAlliance = 44,
        BreakTreaty = 45,
        OfferTribute = 46,
        DemandSubmission = 47,
        InviteAlliance = 55,
        AidAlly = 56,
        LendToNation = 57,
        TakeImfLoan = 58,
        BuildBase = 59,
        BuildFleet = 65,
        BuildAirWing = 69,
        StartResearch = 77,
        SetAirMission = 75,
        DisbandAirWing = 76,
        MoveFleet = 66,
        SetFleetMission = 67,
        DisbandFleet = 68,
        RequestBase = 63,
        CloseBase = 64,

        // covert
        FundRebels = 50,
        RunSpyMission = 51,

        // multiplayer and hosting
        SetStandingOrders = 60,
        AdvanceWorld = 61,
        ClaimNation = 62,

        // scenario and challenge
        SetScenarioGoal = 70,

        // trade
        ImposeSanctions = 91,
        LiftSanctions = 92,
        SignTradePact = 93,

        FileCourtCase = 94,
        SplitArmy = 95,
        SuppressUnrest = 96,

        // country-level diplomacy
        ImproveRelations = 97,
        Propaganda = 98,
        OpenEmbassy = 99,
        CloseEmbassy = 100,
        Mediate = 101,
        CallElection = 102,
        AddressPress = 103,
        MuzzlePress = 104,
        SetInterestRate = 105,
        SetTariff = 106,
        SetProvinceOwner = 107,
        SetProvinceStats = 108,
        SetSocietySpend = 109,
        GiftCharacter = 110,
        ConvertFactory = 111,
        AnswerCard = 112,
        ClaimProvince = 113,
        StartFocus = 115,

        // missiles
        BuildMissile = 85,
        LaunchMissile = 86,

        // console: only accepted in a world that was started with cheats on
        StopArmy = 116,         // halt a march where the army stands, so it can be resumed later
        SetPace = 117,          // normal or forced march

        AddFrontTile = 120,
        ActivateFront = 121,
        ClearFront = 122,

        ApplyCheat = 80
    }
}
