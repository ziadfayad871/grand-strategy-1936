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
            text.AppendLine("Campaign book: " + (self != null ? self.NameArabic : ""));
            text.AppendLine("From " + ArabicText.DateAt(fromTick) + " to " + ArabicText.DateAt(world.Tick));

            // Counted from the very lines below, so the header and the list can never disagree.
            List<DigestLine> lines = EventProse.Digest(world, fromTick, world.Tick, nation, 80);
            CampaignStats stats = EventProse.Stats(lines);
            text.AppendLine("Wars " + ArabicText.Digits(stats.WarsDeclared) +
                            " · Provinces taken " + ArabicText.Digits(stats.ProvincesTaken) +
                            " · Battles " + ArabicText.Digits(stats.BattlesFought) +
                            " · Treaties broken " + ArabicText.Digits(stats.TreatiesBroken));
            text.AppendLine();

            for (int i = 0; i < lines.Count; i++)
            {
                DigestLine line = lines[i];
                text.AppendLine("• " + ArabicText.DateAt(line.Tick) + ": " + line.Text);
            }
            if (lines.Count == 0) text.AppendLine("Nothing worth recording happened in this period.");
            text.AppendLine();
            text.AppendLine(TurningPoint(world, nation, fromTick));
            return text.ToString();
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
            if (biggestValue < 0) return "No turning point yet.";
            string line = EventProse.Line(world, biggest);
            if (line == null) return "No turning point yet.";
            return "Turning point: " + ArabicText.DateAt(biggest.Tick) + ", " + line + ".";
        }
    }
}
