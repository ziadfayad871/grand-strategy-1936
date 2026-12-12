namespace GrandStrategy.Sim.Ai
{
    /// <summary>What a nation can decide to do. Scoring enumerates these; nothing else drives a nation.</summary>
    public enum ActionType : byte
    {
        Idle = 0,
        AttackProvince = 1,
        MoveArmy = 2,
        RecruitArmy = 3,
        BuildFortification = 4,
        OfferPeace = 5,
        ProposeAlliance = 6,
        FundRebels = 7,
        RunSpyMission = 8,
        RaiseTaxes = 9,
        LowerTaxes = 10,
        MergeArmies = 11,
        BuyEquipment = 12,
        FundNuclear = 13,
        BuildBuilding = 15,
        DeclareWar = 17
    }
}
