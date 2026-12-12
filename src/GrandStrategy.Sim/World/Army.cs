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
        public bool UseRoads = true; // a march takes the road's speed when this is on, plain ground when it is off
        public byte MoveProgress;   // 0..100 toward MoveTarget
        public int GeneralId;       // -1 when no general
        public int Experience;      // battle count, feeds general and army quality
        public long CreatedTick;

        /// <summary>Armour and aircraft in this army. They multiply what the men can do instead of adding to the
        /// head count, so a smaller modern force can beat a larger old one.</summary>
        public int Fuel;            // 0..FuelCapacity, spent per province marched
        public bool FastPace;       // a forced march: half the ticks, twice the fuel
        public const int FuelCapacity = 100;
        public int Tanks;
        public int Planes;

        /// <summary>What the armour and aircraft are worth on top of the men: 2% a tank group, 5% a plane
        /// group, and armour means more when the army is defending open ground.</summary>
        public double EquipmentMultiplier
        {
            get
            {
                double bonus = 1.0 + Tanks * 0.02 + Planes * 0.05;
                return bonus > 2.0 ? 2.0 : bonus;
            }
        }

        public int FrontTile = -1;

        public bool IsMoving { get { return MoveTarget >= 0; } }
    }
}
