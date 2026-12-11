using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.CatchUp;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Hosting
{
    public sealed class OrderTicket
    {
        public SimCommand Command;
        public long SubmittedTick;
        public string Player = "";
    }

    /// <summary>
    /// One shared world, advanced on demand. Orders are persisted when they arrive and resolved at the next tick,
    /// with a cap per tick so one player cannot flood the world. A player who disconnects keeps executing their
    /// standing orders until they come back, and the first connection after a gap simulates the gap from the last
    /// checkpoint and reports it. This is the same simulation code the device runs.
    /// </summary>
    public sealed class SharedWorldHost
    {
        private readonly List<OrderTicket> _pending = new List<OrderTicket>();
        private readonly Dictionary<byte, string> _claims = new Dictionary<byte, string>();

        public readonly Simulation Simulation;
        public int MaxOrdersPerTick = 8;

        public SharedWorldHost(Simulation simulation)
        {
            Simulation = simulation ?? throw new ArgumentNullException(nameof(simulation));
        }

        public IReadOnlyDictionary<byte, string> Claims { get { return _claims; } }

        public IReadOnlyList<OrderTicket> PendingOrders { get { return _pending; } }

        public bool Claim(byte nation, string player, out string reason)
        {
            reason = null;
            NationState state = Simulation.World.Nation(nation);
            if (state == null || nation == 0) { reason = "no such nation"; return false; }
            if (_claims.ContainsKey(nation)) { reason = "already claimed"; return false; }
            _claims[nation] = player;
            state.IsHumanControlled = true;
            state.IsAway = false;
            Simulation.World.Events.Append(new SimEvent(Simulation.World.Tick, EventType.NationClaimed, nation, 0, -1, -1, nation, -1, Visibility.Public));
            return true;
        }

        public void SetAway(byte nation, bool away)
        {
            NationState state = Simulation.World.Nation(nation);
            if (state == null) return;
            state.IsAway = away;
        }

        /// <summary>Queue an order. It is persisted with the world and applied at the next tick.</summary>
        public OrderTicket Submit(byte nation, SimCommand command, string player)
        {
            OrderTicket ticket = new OrderTicket { Command = command, SubmittedTick = Simulation.World.Tick, Player = player };
            _pending.Add(ticket);
            return ticket;
        }

        public int ResolvePendingOrders()
        {
            int applied = 0;
            for (int i = 0; i < _pending.Count && applied < MaxOrdersPerTick; i++)
            {
                OrderTicket ticket = _pending[i];
                if (!Simulation.World.Nation(ticket.Command.Actor).IsHumanControlled) continue;
                CommandResult result = Simulation.Apply(ticket.Command);
                if (!result.Accepted) continue;
                _pending.RemoveAt(i);
                i--;
                applied++;
            }
            return applied;
        }

        /// <summary>
        /// Advance the shared world to a tick, applying queued orders as it goes, and return what happened in the
        /// gap. A single tick is the normal case; a large jump is a catch-up after nobody was connected.
        /// </summary>
        public CatchUpReport AdvanceTo(long targetTick, int chunkTicks = 240)
        {
            WorldState world = Simulation.World;
            long from = world.Tick;
            CatchUpReport report = new CatchUpReport { FromTick = from, ToTick = targetTick };
            if (targetTick <= from) return report;

            int firstEvent = world.Events.Count;
            while (world.Tick < targetTick)
            {
                ResolvePendingOrders();
                long next = Math.Min(targetTick, world.Tick + Math.Max(1, chunkTicks));
                Simulation.AdvanceTo(next, false);
                world.LastCheckpointTick = world.Tick;
                report.Chunks++;
            }
            report.ToTick = world.Tick;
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
                }
            }
            return report;
        }
    }
}
