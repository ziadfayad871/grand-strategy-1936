using System.Collections.Generic;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Narrative
{
    public static class CampaignTimeline
    {
        public const int PageSize = 4;

        public static int Category(EventType type)
        {
            switch (type)
            {
                case EventType.WarDeclared: case EventType.NationDefeated: return 1;
                case EventType.PeaceSigned: case EventType.TruceSigned: case EventType.TradePactSigned:
                case EventType.TreatyBroken: case EventType.AllianceFormed: case EventType.AllianceBroken:
                case EventType.CoalitionFormed: return 2;
                case EventType.CampaignDecision: case EventType.FactionRevolt: case EventType.Coup:
                case EventType.ElectionHeld: case EventType.FocusCompleted: return 3;
                default: return 0;
            }
        }

        public static List<SimEvent> Page(WorldState world, byte viewer, int category, int before, out int next)
        {
            var rows = new List<SimEvent>(PageSize);
            next = -1;
            for (int i = before < 0 ? world.Events.Count - 1 : System.Math.Min(before, world.Events.Count - 1); i >= 0; i--)
            {
                SimEvent evt = world.Events[i];
                int kind = Category(evt.Type);
                if (kind == 0 || (category != 0 && category != kind) || !evt.Visibility.IsVisibleTo(viewer)) continue;
                if (rows.Count == PageSize) { next = i; break; }
                rows.Add(evt);
            }
            return rows;
        }
    }
}
