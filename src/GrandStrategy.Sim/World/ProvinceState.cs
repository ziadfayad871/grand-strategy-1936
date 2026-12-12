using System.Collections.Generic;

namespace GrandStrategy.Sim.World
{
    /// <summary>Mutable state of one province. The immutable geography lives in the map file.</summary>
    public sealed class ProvinceState
    {
        public int Id;
        public string NameArabic;   // the name the player reads, copied from the map at world creation
        public string Name;         // the English name from the map, what the interface shows
        public byte Owner;
        public byte Controller;
        public byte Fortification;   // 0..10
        public byte Unrest;          // 0..100
        public byte SupplyLevel;     // 0..100, recomputed from the supply network
        public int Population;       // thousands, derived from province area at world creation
        public int Wealth;           // abstract income points per month
        public byte[] Religion = new byte[GrandStrategy.Sim.Map.ReligionSlot.Count];   // percent shares from the map
        public byte Building;        // GrandStrategy.Sim.Economy.BuildingKind
        public byte BuildProgress;   // 0..100 while under construction
        /// <summary>Schools and hospitals: what the province's people can read, and how well they live. 0..100.</summary>
        public byte Literacy;
        public byte Health = 40;
        public int Food;             // stocks this month, before they are eaten
        public int Water;
        public int Goods;
        public int Weapons;
        /// <summary>This month's population change per mille, and the reason that dominated it. Recomputed, shown.</summary>
        public sbyte GrowthPermille;
        public byte GrowthReason;
        public long OccupiedSince;   // tick the current controller took it, -1 when the owner holds it
        public byte OccupiedFrom;    // the owner it was taken from
        public byte ClaimedBy = 255;  // the nation that says the province is its own, 255 when nobody claims it
        public long ClaimedSince = -1; // the tick the claim was declared
        public byte Resistance;       // 0..100: how close an occupied province is to throwing the occupier out
        public List<ProvinceMemoryEntry> Memory = new List<ProvinceMemoryEntry>();

        public bool IsOccupied { get { return Controller != Owner; } }
        public bool IsCapital { get; set; }
    }
}
