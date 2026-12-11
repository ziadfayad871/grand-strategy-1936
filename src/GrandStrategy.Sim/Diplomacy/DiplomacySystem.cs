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
        /// <summary>What one round of courting a nation costs, in treasury.</summary>
        public const int ImproveRelationsCost = 60;
        /// <summary>How far one round of courting moves the relation.</summary>
        public const int ImproveRelationsGain = 6;
        /// <summary>What a propaganda campaign costs, in treasury.</summary>
        public const int PropagandaCost = 90;
        /// <summary>What a propaganda campaign takes off the target's stability.</summary>
        public const int PropagandaStabilityLoss = 4;
        /// <summary>How far a propaganda campaign pushes the relation down.</summary>
        public const int PropagandaRelationLoss = 10;

        /// <summary>Spending money on the relationship: it costs treasury, it buys goodwill, and it cannot
        /// carry a relation past the ceiling.</summary>
        public static CommandResult ImproveRelations(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            NationState other = world.Nation(command.TargetNation);
            if (other == null || other.Id == actor.Id) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.Treasury < ImproveRelationsCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= ImproveRelationsCost;
            world.SetRelation(actor.Id, other.Id, world.Relation(actor.Id, other.Id) + ImproveRelationsGain);
            world.Events.Append(new SimEvent(world.Tick, EventType.AllianceFormed, actor.Id, other.Id, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Paying to make the other nation's people unhappy: the target loses stability, and the
        /// relation between the two countries falls.</summary>
        public static CommandResult Propaganda(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            NationState other = world.Nation(command.TargetNation);
            if (other == null || other.Id == actor.Id) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.Treasury < PropagandaCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            if (actor.AtWarWith.Contains(other.Id)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            actor.Treasury -= PropagandaCost;
            other.Stability = (byte)Math.Max(0, other.Stability - PropagandaStabilityLoss);
            world.SetRelation(actor.Id, other.Id, world.Relation(actor.Id, other.Id) - PropagandaRelationLoss);
            world.Events.Append(new SimEvent(world.Tick, EventType.SpySucceeded, actor.Id, other.Id, -1, -1, 0, -1, Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public static CommandResult DeclareWar(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            NationState target = world.Nation(targetId);
            if (target == null || targetId == 0 || targetId == actor.Id)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.IsAtWarWith(targetId)) return new CommandResult(CommandOutcome.RejectedAtWar, command);
            // a subject does not get to start wars of its own; its overlord decides
            if (actor.Overlord != Subjects.NoOverlord)
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            // a bloc is a real bond: you do not declare war on your own alliance
            Alliance actorBloc = world.AllianceOf(actor.Id);
            if (actorBloc != null && actorBloc.Contains(targetId))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            Treaty nonAggression = world.FindTreaty(TreatyKind.NonAggression, actor.Id, targetId);
            if (nonAggression != null) Break(simulation, nonAggression, actor.Id, targetId);

            if (!actor.AtWarWith.Contains(targetId)) actor.AtWarWith.Add(targetId);
            if (!target.AtWarWith.Contains(actor.Id)) target.AtWarWith.Add(actor.Id);
            actor.WarsDeclared++;
            target.Grievances[actor.Id] = (byte)Math.Min(255, target.Grievances[actor.Id] + 60);

            world.Events.Append(new SimEvent(world.Tick, EventType.WarDeclared, actor.Id, targetId, -1, -1, 0, -1, Visibility.Public));
            DragAlliesIntoWar(world, actor, target);
            DragVassalsIntoWar(world, actor, target);
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>An attack on one member of a bloc brings the rest of it in, and the attacker's own bloc stands
        /// with the attacker. That is what makes NATO a fact in a war rather than a label on a screen.</summary>
        private static void DragAlliesIntoWar(WorldState world, NationState actor, NationState target)
        {
            Alliance defenderBloc = world.AllianceOf(target.Id);
            if (defenderBloc != null)
            {
                for (int i = 0; i < defenderBloc.Members.Count; i++)
                {
                    NationState ally = world.Nation(defenderBloc.Members[i]);
                    if (ally == null || ally.IsDefeated || ally.Id == target.Id) continue;
                    if (!ally.AtWarWith.Contains(actor.Id)) ally.AtWarWith.Add(actor.Id);
                    if (!actor.AtWarWith.Contains(ally.Id)) actor.AtWarWith.Add(ally.Id);
                }
            }
            Alliance attackerBloc = world.AllianceOf(actor.Id);
            if (attackerBloc != null)
            {
                for (int i = 0; i < attackerBloc.Members.Count; i++)
                {
                    NationState ally = world.Nation(attackerBloc.Members[i]);
                    if (ally == null || ally.IsDefeated || ally.Id == actor.Id) continue;
                    if (!ally.AtWarWith.Contains(target.Id)) ally.AtWarWith.Add(target.Id);
                    if (!target.AtWarWith.Contains(ally.Id)) target.AtWarWith.Add(ally.Id);
                }
            }
        }

        /// <summary>A vassal fights its overlord's war. A protectorate keeps its own peace.</summary>
        private static void DragVassalsIntoWar(WorldState world, NationState actor, NationState target)
        {
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState subject = world.Nations[i];
                if (subject == null || subject.IsDefeated) continue;
                if (subject.Overlord != actor.Id) continue;
                if (!Subjects.FightsForOverlord(subject.Subject)) continue;
                if (!subject.AtWarWith.Contains(target.Id)) subject.AtWarWith.Add(target.Id);
                if (!target.AtWarWith.Contains(subject.Id)) target.AtWarWith.Add(subject.Id);
            }
        }

        /// <summary>Demand that a nation submits as a vassal or a protectorate. Only a nation you have beaten in
        /// war, or one you outnumber two to one, can be made to accept. Costs an envoy from the treasury, ends the
        /// war it was won in, and leaves the grievance behind.</summary>
        public static CommandResult DemandSubmission(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            NationState target = world.Nation(targetId);
            if (target == null || targetId == 0 || targetId == actor.Id || target.IsDefeated)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!Subjects.IsValid(command.Amount) || command.Amount == (int)SubjectKind.Independent)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (target.Subject != SubjectKind.Independent || target.Overlord != Subjects.NoOverlord)
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Overlord != Subjects.NoOverlord)
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            bool atWar = actor.IsAtWarWith(targetId);
            int mine = world.CountControlledBy(actor.Id);
            int theirs = world.CountControlledBy(targetId);
            if (!atWar && mine < theirs * 2)
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < Subjects.DemandCost)
                return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            actor.Treasury -= Subjects.DemandCost;
            target.Subject = (SubjectKind)command.Amount;
            target.Overlord = actor.Id;
            target.Grievances[actor.Id] = (byte)Math.Min(255, target.Grievances[actor.Id] + 40);
            if (atWar) SignPeace(simulation, actor.Id, targetId);
            world.Events.Append(new SimEvent(world.Tick, EventType.SubjectDeclared, actor.Id, targetId, -1, -1,
                command.Amount, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Offer peace on stated terms. The other side weighs them against how the war is going: white
        /// peace, a tribute, or one province handed over.</summary>
        public static CommandResult OfferPeace(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            NationState target = world.Nation(targetId);
            if (target == null || !actor.IsAtWarWith(targetId))
                return new CommandResult(CommandOutcome.RejectedNotAtWar, command);

            PeaceTerm term = PeaceTerms.IsValid(command.Amount) ? (PeaceTerm)command.Amount : PeaceTerm.White;
            int tribute = command.TextId;
            int cede = command.ProvinceId;
            if (term == PeaceTerm.Tribute)
            {
                if (tribute <= 0 || actor.Treasury < tribute)
                    return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            }
            if (term == PeaceTerm.CedeProvince)
            {
                if (cede < 0 || cede >= world.Provinces.Length) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                ProvinceState province = world.Provinces[cede];
                if (province.Owner != actor.Id || province.Controller != actor.Id || province.IsCapital)
                    return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            }

            if (!PeaceTerms.WouldAccept(simulation, target, actor, term, tribute, cede))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            if (term == PeaceTerm.Tribute)
            {
                actor.Treasury -= tribute;
                target.Treasury += tribute;
            }
            else if (term == PeaceTerm.CedeProvince)
            {
                ProvinceState province = world.Provinces[cede];
                province.Owner = target.Id;
                province.Controller = target.Id;
                province.OccupiedSince = -1;
                province.OccupiedFrom = 255;
                target.Grievances[actor.Id] = (byte)Math.Max(0, target.Grievances[actor.Id] - 20);
            }

            SignPeace(simulation, actor.Id, targetId);
            world.Events.Append(new SimEvent(world.Tick, EventType.PeaceSigned, actor.Id, targetId, cede, -1,
                (int)term, -1, Visibility.Public));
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

        /// <summary>Asking a nation to join your bloc. The answer is decided from the record, not from a roll:
        /// a nation that resents you, or that is at war with a member, or that would be dwarfed by the bloc, says
        /// no. A yes costs an envoy from the treasury and puts the member in the bloc for good.</summary>
        public static CommandResult InviteToAlliance(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            NationState target = world.Nation(targetId);
            if (target == null || targetId == 0 || targetId == actor.Id || target.IsDefeated)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            Alliance bloc = world.AllianceOf(actor.Id);
            if (bloc == null) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (bloc.Contains(targetId)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (world.AllianceOf(targetId) != null) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < AllianceInviteCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= AllianceInviteCost;

            bool atWarWithMember = false;
            for (int i = 0; i < bloc.Members.Count; i++)
                if (target.IsAtWarWith(bloc.Members[i])) { atWarWithMember = true; break; }
            bool accepts = !atWarWithMember
                && target.Grievances[actor.Id] <= 60
                && actor.IsAtWarWith(targetId) == false
                && Alliances.Power(world, bloc) >= world.CountControlledBy(targetId) * 2;

            if (!accepts)
            {
                target.Grievances[actor.Id] = (byte)Math.Min(255, target.Grievances[actor.Id] + 6);
                world.Events.Append(new SimEvent(world.Tick, EventType.TreatyBroken, actor.Id, targetId, -1, -1, 0, -1, Visibility.Public));
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            }

            bloc.Members.Add(targetId);
            if (!actor.Allies.Contains(targetId)) actor.Allies.Add(targetId);
            if (!target.Allies.Contains(actor.Id)) target.Allies.Add(actor.Id);
            world.Events.Append(new SimEvent(world.Tick, EventType.AllianceFormed, actor.Id, targetId, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public const int AllianceInviteCost = 12;

        /// <summary>Money or weapons to a member of your bloc. It buys goodwill and nothing else: the grievance
        /// the receiver holds against you drops, which is what keeps a bloc together over a long war.</summary>
        public static CommandResult AidAlly(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte targetId = command.TargetNation;
            NationState target = world.Nation(targetId);
            if (target == null || targetId == 0 || targetId == actor.Id || target.IsDefeated)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            Alliance bloc = world.AllianceOf(actor.Id);
            if (bloc == null || !bloc.Contains(targetId))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            int amount = command.Amount;
            if (amount <= 0) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            bool weapons = command.TextId == 1;
            if (weapons)
            {
                if (actor.Weapons < amount) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
                actor.Weapons -= amount;
                target.Weapons += amount;
            }
            else
            {
                if (actor.Treasury < amount) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
                actor.Treasury -= amount;
                target.Treasury += amount;
            }
            target.Grievances[actor.Id] = (byte)Math.Max(0, target.Grievances[actor.Id] - amount / 4);
            if (target.Stability < 100) target.Stability = (byte)Math.Min(100, target.Stability + 1);
            world.Events.Append(new SimEvent(world.Tick, EventType.TributePaid, actor.Id, targetId, -1, -1, amount, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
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
