using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    public struct Sanction
    {
        public byte Imposer;
        public byte Target;
        public long SinceTick;
    }

    public struct TradePact
    {
        public byte First;
        public byte Second;
        public long SinceTick;
    }

    /// <summary>
    /// Sanctions and free trade are two halves of the same ledger line: a sanction costs the target a fifth of its
    /// income and the imposer a twentieth of its own, and a pact lifts both by a twentieth. Neither is a message.
    /// </summary>
    public static class TradeSystem
    {
        public const double SanctionedLoss = 0.20;
        public const double ImposerCost = 0.05;
        public const double PactGain = 0.08;

        public static bool IsSanctionedBy(WorldState world, byte target, byte imposer)
        {
            for (int i = 0; i < world.Sanctions.Count; i++)
                if (world.Sanctions[i].Target == target && world.Sanctions[i].Imposer == imposer) return true;
            return false;
        }

        public static bool HasPact(WorldState world, byte a, byte b)
        {
            for (int i = 0; i < world.TradePacts.Count; i++)
            {
                TradePact pact = world.TradePacts[i];
                if ((pact.First == a && pact.Second == b) || (pact.First == b && pact.Second == a)) return true;
            }
            return false;
        }

        public static double IncomeMultiplier(WorldState world, byte nation)
        {
            double multiplier = 1.0;
            for (int i = 0; i < world.Sanctions.Count; i++)
            {
                Sanction sanction = world.Sanctions[i];
                if (sanction.Target == nation) multiplier -= SanctionedLoss;
                else if (sanction.Imposer == nation) multiplier -= ImposerCost;
            }
            for (int i = 0; i < world.TradePacts.Count; i++)
            {
                TradePact pact = world.TradePacts[i];
                if (pact.First == nation || pact.Second == nation) multiplier += PactGain;
            }
            return Math.Max(0.2, multiplier);
        }

        public static CommandResult Impose(GrandStrategy.Sim.Engine.Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            byte target = command.TargetNation;
            if (target == 0 || target == actor || target >= world.Nations.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (IsSanctionedBy(world, target, actor)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            world.Sanctions.Add(new Sanction { Imposer = actor, Target = target, SinceTick = world.Tick });
            world.Events.Append(new SimEvent(world.Tick, EventType.SanctionsImposed, actor, target, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public static CommandResult Lift(GrandStrategy.Sim.Engine.Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            byte target = command.TargetNation;
            for (int i = 0; i < world.Sanctions.Count; i++)
            {
                if (world.Sanctions[i].Imposer != actor || world.Sanctions[i].Target != target) continue;
                world.Sanctions.RemoveAt(i);
                world.Events.Append(new SimEvent(world.Tick, EventType.SanctionsLifted, actor, target, -1, -1, 0, -1, Visibility.Public));
                return new CommandResult(CommandOutcome.Accepted, command);
            }
            return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
        }

        public static CommandResult SignPact(GrandStrategy.Sim.Engine.Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            byte other = command.TargetNation;
            if (other == 0 || other == actor || other >= world.Nations.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (HasPact(world, actor, other)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            NationState nation = world.Nation(actor);
            if (nation != null && nation.IsAtWarWith(other)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            world.TradePacts.Add(new TradePact { First = actor, Second = other, SinceTick = world.Tick });
            world.Events.Append(new SimEvent(world.Tick, EventType.TradePactSigned, actor, other, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
