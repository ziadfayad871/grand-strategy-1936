using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Narrative;

namespace GrandStrategy.Sim.World
{
    public sealed class ProvinceHistoryLine
    {
        public long Tick;
        public string DateText;
        public string Text;
        public ProvinceMemoryKind Kind;
        public byte Actor;
        public byte Victim;
    }

    /// <summary>
    /// Province memory: who occupied this province, when, and what happened there. It is written by the systems
    /// that change the province and read by the panel that shows its history; nothing here is reconstructed after
    /// the fact from a guess.
    /// </summary>
    public static class ProvinceMemoryService
    {
        public static List<ProvinceHistoryLine> History(WorldState world, int provinceId)
        {
            List<ProvinceHistoryLine> lines = new List<ProvinceHistoryLine>();
            if (provinceId < 0 || provinceId >= world.Provinces.Length) return lines;
            ProvinceState province = world.Provinces[provinceId];
            for (int i = 0; i < province.Memory.Count; i++)
            {
                ProvinceMemoryEntry entry = province.Memory[i];
                NationState actor = world.Nation(entry.Actor);
                NationState victim = world.Nation(entry.Victim);
                lines.Add(new ProvinceHistoryLine
                {
                    Tick = entry.Tick,
                    DateText = ArabicText.DateAt(entry.Tick),
                    Kind = entry.Kind,
                    Actor = entry.Actor,
                    Victim = entry.Victim,
                    Text = Describe(entry.Kind, actor, victim, entry.Value)
                });
            }
            return lines;
        }

        private static string Describe(ProvinceMemoryKind kind, NationState actor, NationState victim, int value)
        {
            string actorName = actor != null ? actor.NameArabic : "";
            string victimName = victim != null ? victim.NameArabic : "";
            switch (kind)
            {
                case ProvinceMemoryKind.Occupied: return "احتلال بواسطة " + actorName + " من " + victimName;
                case ProvinceMemoryKind.Liberated: return "تحرير من " + actorName;
                case ProvinceMemoryKind.Battle: return "معركة، " + ArabicText.Digits(value) + " ألف قتيل";
                case ProvinceMemoryKind.Massacred: return "مذبحة: " + ArabicText.Digits(value) + " من السكان";
                case ProvinceMemoryKind.Starved: return "مجاعة";
                case ProvinceMemoryKind.Fortified: return "تحصينات جديدة";
                case ProvinceMemoryKind.CapitalHeld: return "العاصمة سقطت في يد " + actorName;
                default: return "حدث";
            }
        }

        /// <summary>
        /// Reputation is the world's memory of a nation, computed from what it actually did: treaty breaks, betrayals
        /// of allies, and how often it took provinces from others. A nation that betrayed an ally stays a betrayer.
        /// </summary>
        public static double Reputation(WorldState world, byte nation)
        {
            NationState state = world.Nation(nation);
            if (state == null) return 1.0;
            double score = 1.0 - (state.TreatyBreaks * 0.18 + state.AllyBetrayals * 0.30);
            for (int i = 0; i < world.Nations.Length; i++)
            {
                NationState other = world.Nations[i];
                if (other == null || other.Id == nation) continue;
                score -= other.Grievances[nation] / 2000.0;
            }
            return score < 0 ? 0 : (score > 1 ? 1 : score);
        }
    }
}
