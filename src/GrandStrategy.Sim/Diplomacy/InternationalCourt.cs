using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>
    /// The court only hears one kind of case: a treaty that was broken. The plaintiff must have been the victim of
    /// the breach, and the ruling is arithmetic on the defendant's treasury, not a coin toss - a tenth of what the
    /// breaker holds goes to the country it wronged, and the record says so.
    /// </summary>
    public static class InternationalCourt
    {
        public const double FineShare = 0.10;
        public const int MinimumFine = 50;
        public const int FilingCost = 20;
        public const long CaseWindowTicks = 2 * 30 * 24;   // two in-game months to bring the case
        public const int DefendantStabilityHit = 2;

        /// <summary>The most recent breach the defendant committed against the plaintiff inside the window.</summary>
        public static bool HasOpenCase(WorldState world, byte plaintiff, byte defendant, out long breachTick)
        {
            breachTick = -1;
            for (int i = world.Events.All.Count - 1; i >= 0; i--)
            {
                SimEvent record = world.Events.All[i];
                if (record.Type != EventType.TreatyBroken) continue;
                if (record.Actor != defendant || record.Target != plaintiff) continue;
                if (world.Tick - record.Tick > CaseWindowTicks) continue;
                breachTick = record.Tick;
                return true;
            }
            return false;
        }

        public static CommandResult File(GrandStrategy.Sim.Engine.Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState plaintiff = world.Nation(actor);
            byte defendantId = command.TargetNation;
            NationState defendant = world.Nation(defendantId);
            if (plaintiff == null || defendant == null || defendantId == actor)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);

            long breachTick;
            if (!HasOpenCase(world, actor, defendantId, out breachTick))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (plaintiff.Treasury < FilingCost)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            plaintiff.Treasury -= FilingCost;
            int fine = Math.Max(MinimumFine, (int)Math.Round(defendant.Treasury * FineShare));
            if (fine > defendant.Treasury) fine = defendant.Treasury;
            defendant.Treasury -= fine;
            plaintiff.Treasury += fine;
            defendant.Stability = (byte)Math.Max(0, defendant.Stability - DefendantStabilityHit);
            defendant.ReputationLoss();
            world.Events.Append(new SimEvent(world.Tick, EventType.CourtRuling, actor, defendantId, -1, -1, fine, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
