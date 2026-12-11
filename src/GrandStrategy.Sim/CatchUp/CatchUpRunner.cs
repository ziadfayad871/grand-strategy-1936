using System;
using System.Collections.Generic;
using System.Diagnostics;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.CatchUp
{
    public sealed class CatchUpItem
    {
        public long Tick;
        public EventType Type;
        public byte Actor;
        public byte Target;
        public int ProvinceId;
        public int Value;
        public string When;
        public string ActorName;
        public string TargetName;
    }

    /// <summary>
    /// What happened while nobody was connected. Every line is an event that really occurred, in order, with the
    /// game date attached, so the player can read who attacked whom and when instead of being told "the world moved".
    /// </summary>
    public sealed class CatchUpReport
    {
        public long FromTick;
        public long ToTick;
        public int Chunks;
        public long ElapsedMilliseconds;
        public int WarsDeclared;
        public int ProvincesTaken;
        public int BattlesFought;
        public int TreatiesBroken;
        public int NationsDefeated;
        public List<CatchUpItem> Items = new List<CatchUpItem>();

        public long TicksSimulated { get { return ToTick - FromTick; } }
    }

    /// <summary>
    /// Offline catch-up. The world is simulated in fixed chunks from the last checkpoint, so a nine hour absence
    /// gives exactly the same world as nine hours of watching, and the cost is seconds because the tick is cheap.
    /// </summary>
    public static class CatchUpRunner
    {
        public static CatchUpReport Run(Simulation simulation, long targetTick, int chunkTicks, int maxReportEvents = 40)
        {
            Stopwatch watch = Stopwatch.StartNew();
            WorldState world = simulation.World;
            CatchUpReport report = new CatchUpReport { FromTick = world.Tick, ToTick = targetTick };
            if (chunkTicks <= 0) chunkTicks = 240;
            int firstEvent = world.Events.Count;

            while (world.Tick < targetTick)
            {
                long next = Math.Min(targetTick, world.Tick + chunkTicks);
                simulation.AdvanceTo(next, false);
                report.Chunks++;
                world.Events.Append(new SimEvent(world.Tick, EventType.CatchUpChunk, world.PlayerNation, 0, -1, -1, report.Chunks, -1, Visibility.Player(world.PlayerNation)));
                world.LastCheckpointTick = world.Tick;
            }

            report.ToTick = world.Tick;
            report.ElapsedMilliseconds = watch.ElapsedMilliseconds;

            for (int i = firstEvent; i < world.Events.Count; i++)
            {
                SimEvent evt = world.Events[i];
                switch (evt.Type)
                {
                    case EventType.WarDeclared: report.WarsDeclared++; break;
                    case EventType.ProvinceOccupied: report.ProvincesTaken++; break;
                    case EventType.BattleFought: report.BattlesFought++; break;
                    case EventType.TreatyBroken: report.TreatiesBroken++; break;
                    case EventType.NationDefeated: report.NationsDefeated++; break;
                    default: continue;
                }
                if (!evt.Visibility.IsVisibleTo(world.PlayerNation)) continue;
                if (report.Items.Count >= maxReportEvents) continue;
                NationState actor = world.Nation(evt.Actor);
                NationState target = world.Nation(evt.Target);
                report.Items.Add(new CatchUpItem
                {
                    Tick = evt.Tick,
                    Type = evt.Type,
                    Actor = evt.Actor,
                    Target = evt.Target,
                    ProvinceId = evt.ProvinceId,
                    Value = evt.Value,
                    When = ArabicText.DateAt(evt.Tick),
                    ActorName = actor != null ? actor.NameArabic : "",
                    TargetName = target != null ? target.NameArabic : ""
                });
            }

            world.Events.Append(new SimEvent(world.Tick, EventType.CatchUpCompleted, world.PlayerNation, 0, -1, -1,
                (int)report.TicksSimulated, -1, Visibility.Player(world.PlayerNation)));
            return report;
        }
    }
}
