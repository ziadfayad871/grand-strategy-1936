namespace GrandStrategy.Sim.World
{
    public enum ProvinceMemoryKind : byte
    {
        Occupied = 1,
        Liberated = 2,
        Battle = 3,
        Massacred = 4,
        Starved = 5,
        Fortified = 6,
        CapitalHeld = 7
    }

    /// <summary>
    /// What happened in one province: who did it, when, and how many people it cost. Province memory is what
    /// lets the map remember an occupation years later, and it feeds the reputation that changes AI behaviour.
    /// </summary>
    public readonly struct ProvinceMemoryEntry
    {
        public readonly long Tick;
        public readonly ProvinceMemoryKind Kind;
        public readonly byte Actor;
        public readonly byte Victim;
        public readonly int Value;

        public ProvinceMemoryEntry(long tick, ProvinceMemoryKind kind, byte actor, byte victim, int value)
        {
            Tick = tick;
            Kind = kind;
            Actor = actor;
            Victim = victim;
            Value = value;
        }
    }
}
