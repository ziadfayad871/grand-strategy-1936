using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Narrative
{
    /// <summary>One thing the people of a country still remember, with the province it happened in.</summary>
    public sealed class MemoryLine
    {
        public string Text;
        public string ProvinceName;
        public string ProvinceNameArabic;
        public long Tick;
    }

    /// <summary>What a nation's people carry: who wronged them, and what happened in their own provinces.</summary>
    public sealed class PeopleMemoryReport
    {
        public List<MemoryLine> Recent = new List<MemoryLine>();
        public List<KeyValuePair<NationState, int>> Grievances = new List<KeyValuePair<NationState, int>>();
        public int OccupiedProvinces;
        public int UnrestFromMemory;      // unrest the memory is adding every month right now
    }

    /// <summary>
    /// The people's memory. A province remembers who occupied it and what happened there, and a nation remembers who
    /// wronged it. The memory is not a label: a province held by a foreign army in the last year keeps a floor under
    /// its unrest, and the anger at a nation that broke a treaty never fully fades.
    /// </summary>
    public static class PeopleMemory
    {
        public const int MonthsOfLivingMemory = 12;
        public const int UnrestPerRememberedOccupation = 2;
        public const int UnrestFloor = 25;          // a province that remembers being occupied does not settle below this

        public static PeopleMemoryReport Of(Simulation simulation, NationState nation)
        {
            PeopleMemoryReport report = new PeopleMemoryReport();
            if (simulation == null || nation == null) return report;
            WorldState world = simulation.World;
            long window = MonthsOfLivingMemory * (long)simulation.Config.EconomyTicks;
            List<KeyValuePair<long, MemoryLine>> recent = new List<KeyValuePair<long, MemoryLine>>();
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Owner != nation.Id && province.Controller != nation.Id) continue;
                if (province.IsOccupied) report.OccupiedProvinces++;
                if (province.IsOccupied && world.Tick - province.OccupiedSince <= window) report.UnrestFromMemory += UnrestPerRememberedOccupation;
                for (int m = 0; m < province.Memory.Count; m++)
                {
                    ProvinceMemoryEntry entry = province.Memory[m];
                    if (world.Tick - entry.Tick > window) continue;
                    // the people remember what their own army did and what was done to it, wherever it happened
                    bool ours = entry.Actor == nation.Id || entry.Victim == nation.Id;
                    if (!ours && province.Owner != nation.Id && province.Controller != nation.Id) continue;
                    NationState actor = world.Nation(entry.Actor);
                    NationState victim = world.Nation(entry.Victim);
                    MemoryLine line = new MemoryLine
                    {
                        Text = Describe(entry, actor, victim),
                        ProvinceName = province.Name,
                        ProvinceNameArabic = province.NameArabic,
                        Tick = entry.Tick
                    };
                    recent.Add(new KeyValuePair<long, MemoryLine>(entry.Tick, line));
                }
            }
            recent.Sort(delegate (KeyValuePair<long, MemoryLine> a, KeyValuePair<long, MemoryLine> b)
            {
                return b.Key.CompareTo(a.Key);
            });
            for (int i = 0; i < recent.Count && i < 3; i++) report.Recent.Add(recent[i].Value);

            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState other = world.Nations[n];
                if (other == null || other.Id == nation.Id) continue;
                int grievance = nation.Grievances[other.Id];
                if (grievance <= 0) continue;
                report.Grievances.Add(new KeyValuePair<NationState, int>(other, grievance));
            }
            report.Grievances.Sort(delegate (KeyValuePair<NationState, int> a, KeyValuePair<NationState, int> b)
            {
                int byValue = b.Value.CompareTo(a.Value);
                return byValue != 0 ? byValue : a.Key.Id.CompareTo(b.Key.Id);
            });
            return report;
        }

        /// <summary>Monthly: a province that remembers an occupation does not settle below its memory's floor.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            long window = MonthsOfLivingMemory * (long)simulation.Config.EconomyTicks;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller == 0) continue;
                if (world.Tick - province.OccupiedSince > window) continue;
                if (!province.IsOccupied && province.OccupiedSince < 0) continue;
                if (province.Unrest >= UnrestFloor) continue;
                province.Unrest = (byte)Math.Min(UnrestFloor, province.Unrest + UnrestPerRememberedOccupation);
            }
        }

        private static string Describe(ProvinceMemoryEntry entry, NationState actor, NationState victim)
        {
            string actorName = actor != null ? actor.NameArabic : "";
            string victimName = victim != null ? victim.NameArabic : "";
            switch (entry.Kind)
            {
                case ProvinceMemoryKind.Occupied: return "احتلها " + actorName;
                case ProvinceMemoryKind.Liberated: return "اتحررت من " + actorName;
                case ProvinceMemoryKind.Battle: return "معركة";
                case ProvinceMemoryKind.Massacred: return "مذبحة";
                case ProvinceMemoryKind.Starved: return "مجاعة";
                case ProvinceMemoryKind.Fortified: return "تحصينات جديدة";
                case ProvinceMemoryKind.CapitalHeld: return "العاصمة وقعت في إيد " + actorName;
                default: return "حدث";
            }
        }
    }
}
