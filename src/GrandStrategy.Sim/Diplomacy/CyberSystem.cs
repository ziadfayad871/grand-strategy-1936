using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    public enum CyberTarget : byte
    {
        Treasury = 0,
        Stability = 1,
        Exhaustion = 2
    }

    /// <summary>
    /// The third arm of a hybrid war, beside agents and propaganda: a cyber operation that costs money, weakens the
    /// target without a single shot, and can be traced back. Success is a seeded roll tilted by how steady each side
    /// is, so the same save always plays out the same way.
    /// </summary>
    public static class CyberSystem
    {
        public const int Cost = 45;
        public const int TreasurySteal = 60;      // what a successful hit lifts out of the target's treasury
        public const int StabilityHit = 4;
        public const int ExhaustionHit = 5;
        public const int DiscoveryGrievance = 30;

        public static CommandResult Attack(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            NationState target = world.Nation(command.TargetNation);
            if (target == null || target.Id == actor.Id) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (command.TextId < (int)CyberTarget.Treasury || command.TextId > (int)CyberTarget.Exhaustion)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.Treasury < Cost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= Cost;

            CyberTarget kind = (CyberTarget)command.TextId;
            double chance = 0.60 + (actor.Stability - target.Stability) / 400.0;
            if (chance < 0.25) chance = 0.25;
            if (chance > 0.85) chance = 0.85;
            bool success = simulation.Rng.NextDouble() < chance;

            if (!success)
            {
                // traced: the target knows who did it, and the world hears about it
                target.Grievances[actor.Id] = (byte)Math.Min(255, target.Grievances[actor.Id] + DiscoveryGrievance);
                actor.Stability = (byte)Math.Max(0, actor.Stability - 2);
                world.Events.Append(new SimEvent(world.Tick, EventType.CyberAttack, actor.Id, target.Id, -1, -1, (int)kind, -1,
                    Visibility.Public));
                return new CommandResult(CommandOutcome.Accepted, command);
            }

            int effect;
            if (kind == CyberTarget.Treasury)
            {
                int taken = Math.Min(TreasurySteal, Math.Max(0, target.Treasury));
                target.Treasury -= taken;
                actor.Treasury += taken;
                effect = taken;
            }
            else if (kind == CyberTarget.Stability)
            {
                effect = Math.Min((int)target.Stability, StabilityHit);
                target.Stability -= (byte)effect;
            }
            else
            {
                effect = Math.Min(100 - target.WarExhaustion, ExhaustionHit);
                target.WarExhaustion += (byte)effect;
            }

            world.Events.Append(new SimEvent(world.Tick, EventType.CyberAttack, actor.Id, target.Id, -1, -1, (int)kind, effect,
                Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
