namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// A named commander. Generals gain experience in battles and lose loyalty when a nation is exhausted;
    /// a general whose loyalty falls far enough may refuse an order, and that refusal is an event like any other.
    /// </summary>
    public sealed class General
    {
        public int Id;
        public byte Nation;
        public string NameKey;     // index into the generated name table, not a free text field
        public byte Skill;         // 0..100
        public byte Loyalty;       // 0..100
        public int Battles;
        public bool Refused;
    }
}
