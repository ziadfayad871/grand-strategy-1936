using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>
    /// War, peace, alliances and broken promises. Every change here is an event, and breaking a promise raises
    /// the other side's grievance permanently, which is what the AI's revenge weight reads later.
    /// </summary>
    public static class DiplomacySystem
    {
        public static CommandResult DeclareWar(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            NationState target = world.Nation(targetId);
            if (target == null || targetId == 0 || targetId == actor.Id)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.IsAtWarWith(targetId)) return new CommandResult(CommandOutcome.RejectedAtWar, command);

            Treaty nonAggression = world.FindTreaty(TreatyKind.NonAggression, actor.Id, targetId);
            if (nonAggression != null) Break(simulation, nonAggression, actor.Id, targetId);

            if (!actor.AtWarWith.Contains(targetId)) actor.AtWarWith.Add(targetId);
            if (!target.AtWarWith.Contains(actor.Id)) target.AtWarWith.Add(actor.Id);
            actor.WarsDeclared++;
            target.Grievances[actor.Id] = (byte)Math.Min(255, target.Grievances[actor.Id] + 60);

            world.Events.Append(new SimEvent(world.Tick, EventType.WarDeclared, actor.Id, targetId, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public static CommandResult OfferPeace(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            NationState target = world.Nation(targetId);
            if (target == null || !actor.IsAtWarWith(targetId))
                return new CommandResult(CommandOutcome.RejectedNotAtWar, command);

            if (!WouldAcceptPeace(simulation, target, actor))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            SignPeace(simulation, actor.Id, targetId);
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>
        /// The other side answers at once, from its own state: exhaustion, how much it has lost, and how the
        /// war is going. Deterministic, so the same world always gives the same answer.
        /// </summary>
        public static bool WouldAcceptPeace(Simulation simulation, NationState responder, NationState other)
        {
            WorldState world = simulation.World;
            if (responder.WarExhaustion >= 40) return true;
            int mine = world.CountControlledBy(responder.Id);
            int theirs = world.CountControlledBy(other.Id);
            if (mine * 3 < theirs) return true;
            if (responder.Treasury <= 0 && mine < theirs) return true;
            return false;
        }

        public static void SignPeace(Simulation simulation, byte a, byte b)
        {
            WorldState world = simulation.World;
            NationState first = world.Nation(a);
            NationState second = world.Nation(b);
            if (first != null) first.AtWarWith.Remove(b);
            if (second != null) second.AtWarWith.Remove(a);
            world.Treaties.Add(new Treaty
            {
                Id = world.NextTreatyId++,
                Kind = TreatyKind.Peace,
                A = a,
                B = b,
                SinceTick = world.Tick,
                ExpiryTick = world.Tick + SimulationConfigConstants.PeaceTicks,
                BrokenBy = 255,
                BrokenTick = -1
            });
            world.Events.Append(new SimEvent(world.Tick, EventType.PeaceSigned, a, b, -1, -1, 0, -1, Visibility.Public));
        }

        public static CommandResult AcceptPeace(Simulation simulation, SimCommand command, NationState actor)
        {
            return OfferPeace(simulation, command, actor);
        }

        public static CommandResult ProposeAlliance(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            NationState target = world.Nation(targetId);
            if (target == null || targetId == 0 || targetId == actor.Id)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.IsAtWarWith(targetId) || actor.IsAlliedWith(targetId))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (target.Grievances[actor.Id] > 80 || target.ReputationScore() < 0.4)
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            if (!actor.Allies.Contains(targetId)) actor.Allies.Add(targetId);
            if (!target.Allies.Contains(actor.Id)) target.Allies.Add(actor.Id);
            world.Treaties.Add(new Treaty
            {
                Id = world.NextTreatyId++,
                Kind = TreatyKind.Alliance,
                A = actor.Id,
                B = targetId,
                SinceTick = world.Tick,
                ExpiryTick = -1,
                BrokenBy = 255,
                BrokenTick = -1
            });
            world.Events.Append(new SimEvent(world.Tick, EventType.AllianceFormed, actor.Id, targetId, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public static CommandResult AcceptAlliance(Simulation simulation, SimCommand command, NationState actor)
        {
            return ProposeAlliance(simulation, command, actor);
        }

        public static CommandResult BreakTreaty(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            Treaty treaty = null;
            for (int i = 0; i < world.Treaties.Count; i++)
            {
                Treaty candidate = world.Treaties[i];
                if (candidate.IsBroken || !candidate.Involves(actor.Id) || !candidate.Involves(targetId)) continue;
                treaty = candidate;
                break;
            }
            if (treaty == null) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            Break(simulation, treaty, actor.Id, targetId);
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        private static void Break(Simulation simulation, Treaty treaty, byte breaker, byte victimId)
        {
            WorldState world = simulation.World;
            treaty.BrokenBy = breaker;
            treaty.BrokenTick = world.Tick;
            NationState victim = world.Nation(victimId);
            NationState breakerNation = world.Nation(breaker);
            if (breakerNation != null)
            {
                breakerNation.TreatyBreaks++;
                breakerNation.Allies.Remove(victimId);
            }
            if (victim != null)
            {
                victim.Allies.Remove(breaker);
                victim.Grievances[breaker] = (byte)Math.Min(255, victim.Grievances[breaker] + 90);
                if (treaty.Kind == TreatyKind.Alliance) breakerNation.AllyBetrayals++;
            }
            world.Events.Append(new SimEvent(world.Tick, EventType.TreatyBroken, breaker, victimId, -1, -1, (int)treaty.Kind, -1, Visibility.Public));
        }

        public static CommandResult OfferTribute(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            NationState target = world.Nation(command.TargetNation);
            if (target == null || command.Amount <= 0 || actor.Treasury < command.Amount)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= command.Amount;
            target.Treasury += command.Amount;
            target.Grievances[actor.Id] = (byte)Math.Max(0, target.Grievances[actor.Id] - 20);
            world.Events.Append(new SimEvent(world.Tick, EventType.TributePaid, actor.Id, target.Id, -1, -1, command.Amount, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }

    public static class SimulationConfigConstants
    {
        public const long PeaceTicks = 24 * 30 * 12; // a year of guaranteed peace
    }
}
