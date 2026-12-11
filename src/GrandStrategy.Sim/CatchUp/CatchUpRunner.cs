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
        public string Text;         // the Arabic sentence the player reads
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

            // Counters and lines come from the same window and the same visibility filter, so the summary at the
            // top of the sheet always adds up to the list underneath it.
            List<DigestLine> lines = EventProse.Digest(world, report.FromTick, report.ToTick, world.PlayerNation, maxReportEvents);
            CampaignStats stats = EventProse.Stats(lines);
            report.WarsDeclared = stats.WarsDeclared;
            report.ProvincesTaken = stats.ProvincesTaken;
            report.BattlesFought = stats.BattlesFought;
            report.TreatiesBroken = stats.TreatiesBroken;
            report.NationsDefeated = stats.NationsDefeated;

            for (int i = 0; i < lines.Count; i++)
            {
                DigestLine line = lines[i];
                NationState actor = world.Nation(line.Actor);
                NationState target = world.Nation(line.Target);
                report.Items.Add(new CatchUpItem
                {
                    Tick = line.Tick,
                    Type = line.Kind,
                    Actor = line.Actor,
                    Target = line.Target,
                    ProvinceId = line.ProvinceId,
                    When = ArabicText.DateAt(line.Tick),
                    ActorName = actor != null ? actor.NameArabic : "",
                    TargetName = target != null ? target.NameArabic : "",
                    Text = line.Text
                });
            }

            world.Events.Append(new SimEvent(world.Tick, EventType.CatchUpCompleted, world.PlayerNation, 0, -1, -1,
                (int)report.TicksSimulated, -1, Visibility.Player(world.PlayerNation)));
            return report;
        }
    }
}
