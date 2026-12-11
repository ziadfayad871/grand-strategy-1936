namespace GrandStrategy.Sim.World
{
    public enum ArmyStance : byte
    {
        Defensive = 0,
        Aggressive = 1,
        Foraging = 2,
        Retreating = 3
    }

    /// <summary>
    /// One army in one province. Movement is a province-to-province order with a progress counter, so a long
    /// march is visible on the map and can be interrupted, and the same order resolves identically offline.
    /// </summary>
    public sealed class Army
    {
        public int Id;
        public byte Nation;
        public int ProvinceId;
        public int Strength;        // men, in thousands
        public byte Morale;         // 0..100
        public byte Supply;         // 0..100, set from the province supply network
        public ArmyStance Stance;
        public int MoveTarget;      // -1 when standing still
        public byte MoveProgress;   // 0..100 toward MoveTarget
        public int GeneralId;       // -1 when no general
        public int Experience;      // battle count, feeds general and army quality
        public long CreatedTick;

        public bool IsMoving { get { return MoveTarget >= 0; } }
    }
}
