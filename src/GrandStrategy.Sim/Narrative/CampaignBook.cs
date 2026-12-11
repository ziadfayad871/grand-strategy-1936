using System;
using System.Collections.Generic;
using System.Text;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Narrative
{
    /// <summary>
    /// The campaign book: a readable history of the war, generated on demand from the event log, with names,
    /// dates and turning points. It is shareable as plain text and it invents nothing: every line is an event.
    /// </summary>
    public static class CampaignBook
    {
        public static string Build(WorldState world, byte nation, long fromTick = 0)
        {
            NationState self = world.Nation(nation);
            StringBuilder text = new StringBuilder();
            text.AppendLine("كتاب الحملة: " + (self != null ? self.NameArabic : ""));
            text.AppendLine("من " + ArabicText.DateAt(fromTick) + " إلى " + ArabicText.DateAt(world.Tick));
            text.AppendLine();

            List<SimEvent> events = world.Events.Between(fromTick, world.Tick);
            int written = 0;
            for (int i = 0; i < events.Count; i++)
            {
                SimEvent evt = events[i];
                if (!evt.Visibility.IsVisibleTo(nation)) continue;
                string line = Describe(world, evt);
                if (line == null) continue;
                text.AppendLine("• " + ArabicText.DateAt(evt.Tick) + ": " + line);
                written++;
            }
            if (written == 0) text.AppendLine("لم يحدث شيء يستحق التدوين في هذه الفترة.");
            text.AppendLine();
            text.AppendLine(TurningPoint(world, nation, fromTick));
            return text.ToString();
        }

        private static string Describe(WorldState world, SimEvent evt)
        {
            NationState actor = world.Nation(evt.Actor);
            NationState target = world.Nation(evt.Target);
            string actorName = actor != null ? actor.NameArabic : "";
            string targetName = target != null ? target.NameArabic : "";
            switch (evt.Type)
            {
                case EventType.WarDeclared:
                    return "أعلنت " + actorName + " الحرب على " + targetName;
                case EventType.PeaceSigned:
                    return "صُلح بين " + actorName + " و" + targetName;
                case EventType.AllianceFormed:
                    return "تحالف بين " + actorName + " و" + targetName;
                case EventType.TreatyBroken:
                    return "نقضت " + actorName + " معاهدة مع " + targetName;
                case EventType.ProvinceOccupied:
                    return "احتلت " + actorName + " ولاية " + ProvinceName(world, evt.ProvinceId) + " من " + targetName;
                case EventType.BattleFought:
                    return "معركة في " + ProvinceName(world, evt.ProvinceId) + ": " + ArabicText.Digits(evt.Value) + " ألف رجل";
                case EventType.NationDefeated:
                    return "سقطت عاصمة " + targetName + " في يد " + actorName;
                case EventType.CoalitionFormed:
                    return "تحالف دولي ضد " + targetName;
                case EventType.Coup:
                    return "انقلاب في " + actorName;
                case EventType.Strike:
                    return "إضرابات في " + actorName;
                case EventType.SpyExposed:
                    return "انكشف جاسوس لـ" + actorName + " في " + targetName;
                default:
                    return null;
            }
        }

        private static string ProvinceName(WorldState world, int provinceId)
        {
            if (provinceId < 0 || provinceId >= world.Provinces.Length) return "";
            return "#" + ArabicText.Digits(provinceId);
        }

        private static string TurningPoint(WorldState world, byte nation, long fromTick)
        {
            List<SimEvent> events = world.Events.Between(fromTick, world.Tick);
            SimEvent biggest = default;
            int biggestValue = -1;
            for (int i = 0; i < events.Count; i++)
            {
                SimEvent evt = events[i];
                if (evt.Type != EventType.BattleFought && evt.Type != EventType.ProvinceOccupied) continue;
                if (evt.Actor != nation && evt.Target != nation) continue;
                if (evt.Value <= biggestValue) continue;
                biggestValue = evt.Value;
                biggest = evt;
            }
            if (biggestValue < 0) return "لم تكن هناك نقطة تحول بعد.";
            return "نقطة التحول: " + ArabicText.DateAt(biggest.Tick) + "، " + Describe(world, biggest) + ".";
        }
    }
}
