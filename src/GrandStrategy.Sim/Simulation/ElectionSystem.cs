using System;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Politics
{
    /// <summary>
    /// Elections are the one place the country answers back. Only a republic holds them; every other form keeps the
    /// government it has. The result comes from the state the country is actually in - stability, unrest and war
    /// exhaustion - plus the seeded RNG, so the same save always elects the same parliament.
    /// </summary>
    public static class ElectionSystem
    {
        public const long TermTicks = 4 * 12 * 30 * 24;   // four in-game years
        public const int TurnoutCost = 20;                 // what holding the vote costs from the treasury

        public static void Seed(WorldState world, NationState nation, DeterministicRandom rng)
        {
            int ruling = rng.NextInt(0, Parties.Count);
            nation.RulingParty = (byte)ruling;
            // the governing bloc holds the largest bloc of seats, and the rest split what is left
            byte[] share = new byte[Parties.Count];
            share[ruling] = 60;
            int remaining = 40;
            for (int party = 0; party < Parties.Count; party++)
            {
                if (party == ruling) continue;
                int value = remaining > 12 ? rng.NextInt(6, remaining - 6) : remaining / 2;
                if (value < 3) value = 3;
                if (value > remaining) value = remaining;
                share[party] = (byte)value;
                remaining -= value;
            }
            if (remaining > 0) share[ruling] += (byte)remaining;
            nation.PartyShare = share;
            nation.NextElectionTick = nation.Government == Government.Republic
                ? world.Tick + TermTicks
                : long.MaxValue;
        }

        private static byte[] Shares(int a, int b, int c, int d)
        {
            return new byte[] { (byte)a, (byte)b, (byte)c, (byte)d };
        }

        /// <summary>The vote itself: the country's mood moves the seats, then the largest bloc governs.</summary>
        public static void Hold(GrandStrategy.Sim.Engine.Simulation simulation, NationState nation)
        {
            WorldState world = simulation.World;
            if (nation.Government != Government.Republic) return;

            int unrest = 0, held = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                if (world.Provinces[i].Controller != nation.Id) continue;
                unrest += world.Provinces[i].Unrest;
                held++;
            }
            int averageUnrest = held > 0 ? unrest / held : 0;
            // a stable country returns the government; unrest and exhaustion push the vote to the opposition
            int mood = nation.Stability - averageUnrest - (nation.WarExhaustion / 2);
            int[] raw = new int[4];
            for (int party = 0; party < 4; party++)
            {
                int baseShare = nation.PartyShare[party];
                int pull = party == nation.RulingParty ? mood / 2 : -mood / 3;
                raw[party] = Math.Max(2, baseShare + pull + simulation.Rng.NextInt(-6, 7));
            }
            int total = 0;
            for (int party = 0; party < 4; party++) total += raw[party];
            int running = 0, largest = 0;
            for (int party = 0; party < 4; party++)
            {
                int share = party == 3 ? 100 - running : (raw[party] * 100) / Math.Max(1, total);
                nation.PartyShare[party] = (byte)Math.Max(0, Math.Min(100, share));
                running += share;
                if (nation.PartyShare[party] > nation.PartyShare[largest]) largest = party;
            }
            bool changed = largest != nation.RulingParty;
            nation.RulingParty = (byte)largest;
            nation.Stability = (byte)Math.Max(0, Math.Min(100, nation.Stability + (changed ? -2 : 3)));
            nation.NextElectionTick = world.Tick + TermTicks;
            world.Events.Append(new SimEvent(world.Tick, EventType.ElectionHeld, nation.Id, nation.Id, -1, -1, largest, changed ? 1 : 0, Visibility.Public));
        }

        /// <summary>Calling the vote early: it costs the turnout money, it unsettles the country, and then the
        /// country votes. A government with no elections cannot call one.</summary>
        public static GrandStrategy.Sim.Commands.CommandResult CallEarly(GrandStrategy.Sim.Engine.Simulation simulation,
            GrandStrategy.Sim.Commands.SimCommand command, GrandStrategy.Sim.World.NationState nation)
        {
            if (nation == null) return new GrandStrategy.Sim.Commands.CommandResult(GrandStrategy.Sim.Commands.CommandOutcome.RejectedInvalidActor, command);
            if (nation.Government != GrandStrategy.Sim.World.Government.Republic)
                return new GrandStrategy.Sim.Commands.CommandResult(GrandStrategy.Sim.Commands.CommandOutcome.RejectedNotAllowed, command);
            if (nation.Treasury < TurnoutCost)
                return new GrandStrategy.Sim.Commands.CommandResult(GrandStrategy.Sim.Commands.CommandOutcome.RejectedInsufficientFunds, command);
            nation.Treasury -= TurnoutCost;
            // calling it early is itself a campaign issue: the country does not like being asked twice
            nation.Stability = (byte)Math.Max(0, nation.Stability - 2);
            Hold(simulation, nation);
            return new GrandStrategy.Sim.Commands.CommandResult(GrandStrategy.Sim.Commands.CommandOutcome.Accepted, command);
        }

        /// <summary>Called once a day from the politics pass: a due election is held, nothing else.</summary>
        public static void Step(GrandStrategy.Sim.Engine.Simulation simulation, NationState nation)
        {
            WorldState world = simulation.World;
            if (nation.Government != Government.Republic) return;
            if (nation.NextElectionTick == long.MaxValue || world.Tick < nation.NextElectionTick) return;
            Hold(simulation, nation);
        }
    }
}
