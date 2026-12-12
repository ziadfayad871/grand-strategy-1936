using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Military
{
    /// <summary>
    /// An occupied province is not a province you own. Its people keep working against you: the resistance rises
    /// every day there is no army of yours standing in it, and it falls while one is. Left alone long enough the
    /// province throws you out and goes back to its owner. A province you claimed is the exception: its people
    /// expected you, so it resists at half the rate.
    /// </summary>
    public static class OccupationResistance
    {
        public const int DailyRise = 2;
        public const int ClaimedRise = 1;
        public const int GarrisonFall = 4;
        public const int RevoltAt = 80;

        public static void Daily(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (!province.IsOccupied)
                {
                    if (province.Resistance > 0) province.Resistance = (byte)Math.Max(0, province.Resistance - GarrisonFall);
                    continue;
                }
                bool garrisoned = false;
                List<Army> here = world.ArmiesIn(province.Id);
                for (int a = 0; a < here.Count; a++)
                {
                    if (here[a].Nation != province.Controller) continue;
                    if (here[a].Strength <= 0) continue;
                    garrisoned = true;
                    break;
                }
                if (garrisoned)
                {
                    province.Resistance = (byte)Math.Max(0, province.Resistance - GarrisonFall);
                    continue;
                }
                int rise = Claims.IsClaimedBy(province, province.Controller) ? ClaimedRise : DailyRise;
                province.Resistance = (byte)Math.Min(100, province.Resistance + rise);
                if (province.Resistance < RevoltAt) continue;

                // the province goes back: the occupier's army was not there to hold it
                byte occupier = province.Controller;
                province.Controller = province.Owner;
                province.OccupiedSince = -1;
                province.OccupiedFrom = 255;
                province.Resistance = 0;
                province.Memory.Add(new ProvinceMemoryEntry(world.Tick, ProvinceMemoryKind.Liberated, province.Owner, occupier, province.Id));
                world.Events.Append(new SimEvent(world.Tick, EventType.ProvinceRevolted, province.Owner, occupier,
                    province.Id, -1, 0, -1, Visibility.Public));
            }
        }
    }
}
