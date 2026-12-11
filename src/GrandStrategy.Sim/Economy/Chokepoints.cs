using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>
    /// The handful of waterways that decide who pays for world trade. The nation holding the province that commands
    /// a chokepoint takes a share of the traffic passing through it; a war or an occupation closes it, and a closed
    /// waterway earns nobody anything and costs every trading nation something. The state is derived from the world
    /// every time it is asked for, so it cannot drift out of step with who actually holds the ground.
    /// </summary>
    public static class Chokepoints
    {
        public sealed class Point
        {
            public string NameArabic;
            public double Lon;
            public double Lat;
            public int Traffic;   // relative weight of the traffic that passes here
        }

        public static readonly Point[] All =
        {
            new Point { NameArabic = "Suez Canal", Lon = 32.55, Lat = 29.97, Traffic = 10 },
            new Point { NameArabic = "Bosphorus Strait", Lon = 29.05, Lat = 41.05, Traffic = 8 },
            new Point { NameArabic = "Strait of Gibraltar", Lon = -5.40, Lat = 36.05, Traffic = 7 },
            new Point { NameArabic = "Strait of Hormuz", Lon = 56.50, Lat = 26.60, Traffic = 10 },
            new Point { NameArabic = "Bab-el-Mandeb", Lon = 43.50, Lat = 12.40, Traffic = 7 },
            new Point { NameArabic = "Panama Canal", Lon = -79.60, Lat = 9.15, Traffic = 6 },
            new Point { NameArabic = "Danish Straits", Lon = 12.75, Lat = 55.70, Traffic = 4 }
        };

        /// <summary>The province that commands each waterway, in the same order as <see cref="All"/>. -1 when the
        /// map has nothing within reach of the point.</summary>
        public static int[] Resolve(ProvinceMap map)
        {
            int[] ids = new int[All.Length];
            for (int i = 0; i < All.Length; i++)
                ids[i] = map.FindProvinceAt(All[i].Lon, All[i].Lat, 1.5);
            return ids;
        }

        public sealed class Status
        {
            public string NameArabic;
            public int ProvinceId;
            public byte Holder;      // the nation that owns the province, which is who takes the share
            public bool Open;
            public int Income;       // what the holder is paid per month while it is open
        }

        /// <summary>What each waterway is worth this month, and whether anything is getting through it.</summary>
        public static List<Status> Snapshot(Simulation simulation, int[] provinceIds)
        {
            WorldState world = simulation.World;
            ProvinceMap map = simulation.Map;
            List<Status> result = new List<Status>(All.Length);
            int goodsTotal = 0;
            for (int i = 1; i < world.Nations.Length; i++) goodsTotal += world.Nations[i].Goods;

            for (int i = 0; i < All.Length; i++)
            {
                int provinceId = provinceIds != null && i < provinceIds.Length ? provinceIds[i] : -1;
                Status status = new Status { NameArabic = All[i].NameArabic, ProvinceId = provinceId, Open = false };
                if (provinceId < 0 || provinceId >= world.Provinces.Length)
                {
                    result.Add(status);
                    continue;
                }
                ProvinceState province = world.Provinces[provinceId];
                status.Holder = province.Owner;
                NationState holder = world.Nation(province.Owner);
                // open only while the sovereign still stands on its own ground and is not at war: a war is a
                // blockade, and an occupied waterway is somebody else's guns looking down it
                bool occupied = province.Controller != province.Owner;
                bool atWar = holder != null && holder.AtWarWith.Count > 0;
                status.Open = holder != null && !occupied && !atWar;
                status.Income = status.Open ? Share(All[i].Traffic, goodsTotal) : 0;
                result.Add(status);
            }
            return result;
        }

        private static int Share(int traffic, int goodsTotal)
        {
            // a small, capped slice: the point of the waterway is leverage, not a money printer
            int share = (traffic * (10 + goodsTotal / 400)) / 20;
            return Math.Max(1, Math.Min(40, share));
        }

        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            SimulationConfig config = simulation.Config;
            int[] provinceIds = Resolve(simulation.Map);
            List<Status> snapshot = Snapshot(simulation, provinceIds);

            bool anyClosed = false;
            for (int i = 0; i < snapshot.Count; i++)
            {
                Status status = snapshot[i];
                if (status.ProvinceId < 0) continue;
                if (!status.Open) { anyClosed = true; continue; }
                NationState holder = world.Nation(status.Holder);
                if (holder == null || holder.IsDefeated) continue;
                holder.Treasury += status.Income;
                if (holder.Treasury > config.MaxTreasury) holder.Treasury = config.MaxTreasury;
                holder.TradeIncome += status.Income;
            }

            // a closed waterway costs the traders: every nation that has goods moving pays for the detour
            if (anyClosed)
            {
                for (int i = 1; i < world.Nations.Length; i++)
                {
                    NationState nation = world.Nations[i];
                    if (nation.IsDefeated || nation.Goods <= 0) continue;
                    nation.Treasury = Math.Max(0, nation.Treasury - 1);
                    nation.TradeIncome -= 1;
                }
            }
        }

        /// <summary>Which waterway, if any, sits in this province.</summary>
        public static Point At(int provinceId, int[] provinceIds)
        {
            if (provinceIds == null) return null;
            for (int i = 0; i < provinceIds.Length; i++)
                if (provinceIds[i] == provinceId) return All[i];
            return null;
        }
    }
}
