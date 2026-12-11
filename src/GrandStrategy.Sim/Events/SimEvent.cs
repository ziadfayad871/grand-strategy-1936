namespace GrandStrategy.Sim.Events
{
    /// <summary>
    /// One row of the append-only log. It records the tick, the type, the actors, the province, the cause
    /// (the decision record that produced it, with the scores behind that decision) and who may see it.
    /// It holds numbers and ids only; every sentence the player reads is rendered from these values later,
    /// so an explanation can never say something the simulation did not compute.
    /// </summary>
    public readonly struct SimEvent
    {
        public readonly long Tick;
        public readonly EventType Type;
        public readonly byte Actor;
        public readonly byte Target;
        public readonly int ProvinceId;
        public readonly int ArmyId;
        public readonly int Value;
        public readonly int CauseDecisionId;
        public readonly Visibility Visibility;

        public SimEvent(long tick, EventType type, byte actor, byte target, int provinceId, int armyId, int value,
            int causeDecisionId, Visibility visibility)
        {
            Tick = tick;
            Type = type;
            Actor = actor;
            Target = target;
            ProvinceId = provinceId;
            ArmyId = armyId;
            Value = value;
            CauseDecisionId = causeDecisionId;
            Visibility = visibility;
        }

        public static SimEvent Simple(long tick, EventType type, byte actor, int provinceId = -1, int value = 0)
        {
            return new SimEvent(tick, type, actor, 0, provinceId, -1, value, -1, Visibility.Public);
        }

        public override string ToString()
        {
            return "t" + Tick + " " + Type + " actor=" + Actor + " target=" + Target + " prov=" + ProvinceId +
                   " army=" + ArmyId + " value=" + Value + " cause=" + CauseDecisionId + " vis=" + Visibility.Scope;
        }
    }
}
