using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>One embassy: who keeps it, on whose soil, and since when.</summary>
    public sealed class Embassy
    {
        public byte Owner;
        public byte Host;
        public long SinceTick;
    }

    /// <summary>
    /// War, peace, alliances and broken promises. Every change here is an event, and breaking a promise raises
    /// the other side's grievance permanently, which is what the AI's revenge weight reads later.
    /// </summary>
    public static class DiplomacySystem
    {
        /// <summary>What it costs to open an embassy abroad, and what the building is worth.</summary>
        public const int EmbassyCost = 120;
        public const int EmbassyOpeningGain = 5;
        public const int EmbassyMonthlyDrift = 1;
        public const int EmbassyCeiling = 80;
        public const int EmbassyClosingLoss = 10;
        /// <summary>A third country carrying a message between two governments.</summary>
        public const int MediationCost = 80;
        public const int MediationGain = 12;

        public static Embassy Find(WorldState world, byte owner, byte host)
        {
            for (int i = 0; i < world.Embassies.Count; i++)
            {
                Embassy embassy = world.Embassies[i];
                if (embassy.Owner == owner && embassy.Host == host) return embassy;
            }
            return null;
        }

        /// <summary>Opening an embassy: it costs treasury, it buys a little goodwill now, and it keeps buying a
        /// little every month while it stands. A government at war with us will not take one.</summary>
        public static CommandResult OpenEmbassy(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            NationState other = world.Nation(command.TargetNation);
            if (other == null || other.Id == actor.Id || other.IsDefeated) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.IsAtWarWith(other.Id)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (Find(world, actor.Id, other.Id) != null) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (world.Relation(actor.Id, other.Id) <= -60) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < EmbassyCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= EmbassyCost;
            world.Embassies.Add(new Embassy { Owner = actor.Id, Host = other.Id, SinceTick = world.Tick });
            world.SetRelation(actor.Id, other.Id, world.Relation(actor.Id, other.Id) + EmbassyOpeningGain);
            world.Events.Append(new SimEvent(world.Tick, EventType.AllianceFormed, actor.Id, other.Id, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Closing an embassy is free and costs the relationship.</summary>
        public static CommandResult CloseEmbassy(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            byte host = command.TargetNation;
            for (int i = 0; i < world.Embassies.Count; i++)
            {
                if (world.Embassies[i].Owner != actor.Id || world.Embassies[i].Host != host) continue;
                world.Embassies.RemoveAt(i);
                world.SetRelation(actor.Id, host, world.Relation(actor.Id, host) - EmbassyClosingLoss);
                world.Events.Append(new SimEvent(world.Tick, EventType.TreatyBroken, actor.Id, host, -1, -1, 0, -1, Visibility.Public));
                return new CommandResult(CommandOutcome.Accepted, command);
            }
            return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
        }

        /// <summary>Mediation: a country we have an embassy in carries our message to a third government, and the
        /// relationship with that third country improves. The go-between must be on speaking terms with both.</summary>
        public static CommandResult Mediate(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            NationState target = world.Nation(command.TargetNation);
            if (target == null || target.Id == actor.Id || target.IsDefeated) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            NationState goBetween = command.Amount > 0 && command.Amount < world.Nations.Length ? world.Nation((byte)command.Amount) : null;
            if (goBetween == null || goBetween.Id == actor.Id || goBetween.Id == target.Id) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (Find(world, actor.Id, goBetween.Id) == null) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (goBetween.IsAtWarWith(target.Id) || actor.IsAtWarWith(goBetween.Id)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (world.Relation(goBetween.Id, target.Id) < 0) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < MediationCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= MediationCost;
            world.SetRelation(actor.Id, target.Id, world.Relation(actor.Id, target.Id) + MediationGain);
            world.Events.Append(new SimEvent(world.Tick, EventType.AllianceFormed, actor.Id, target.Id, -1, -1, goBetween.Id, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Every month an embassy stands it moves the relationship a point closer, up to a ceiling: the
        /// staff on the ground do the work, not a button.</summary>
        public static void MonthlyDrift(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 0; i < world.Embassies.Count; i++)
            {
                Embassy embassy = world.Embassies[i];
                int relation = world.Relation(embassy.Owner, embassy.Host);
                if (relation >= EmbassyCeiling) continue;
                world.SetRelation(embassy.Owner, embassy.Host, relation + EmbassyMonthlyDrift);
            }
        }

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
            Treaty truce = world.FindTreaty(TreatyKind.Truce, actor.Id, targetId);
            if (truce != null && truce.IsActive(world.Tick))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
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
            // the goal is set before the first shot, and a settlement is measured against it
            WarGoal goal = command.TextId >= 0 && command.TextId <= (int)WarGoal.Punish ? (WarGoal)command.TextId : WarGoal.Conquest;
            world.Wars.Add(new War
            {
                Id = world.Wars.Count,
                Attacker = actor.Id,
                Defender = targetId,
                StartTick = world.Tick,
                Goal = goal,
                GoalProvince = command.ProvinceId
            });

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
            int score, demand;
            bool accepts = WouldAcceptTerms(simulation, actor, target, term, tribute, cede, out score, out demand);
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

            if (term == PeaceTerm.Truce)
            {
                if (!accepts)
                    return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
                SignTruce(simulation, actor.Id, targetId);
                world.Events.Append(new SimEvent(world.Tick, EventType.TruceSigned, actor.Id, targetId, -1, -1, 0, -1, Visibility.Public));
                return new CommandResult(CommandOutcome.Accepted, command);
            }

            if (!accepts)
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

            SignPeace(simulation, actor.Id, targetId, term, cede);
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

        /// <summary>A ceasefire: the fighting stops, nobody gives up ground, and the war stays unsettled until it
        /// lapses. It is the way out of a war that neither side can win, and it is cheaper than peace.</summary>
        public static void SignTruce(Simulation simulation, byte a, byte b)
        {
            WorldState world = simulation.World;
            NationState first = world.Nation(a);
            NationState second = world.Nation(b);
            if (first != null && first.AtWarWith.Remove(b)) Politics.FactionSystem.OnPeaceMade(first);
            if (second != null && second.AtWarWith.Remove(a)) Politics.FactionSystem.OnPeaceMade(second);
            War ended = world.FindWar(a, b);
            if (ended != null) ended.EndTick = world.Tick;
            world.Treaties.Add(new Treaty
            {
                Id = world.NextTreatyId++,
                Kind = TreatyKind.Truce,
                A = a,
                B = b,
                SinceTick = world.Tick,
                ExpiryTick = world.Tick + SimulationConfigConstants.TruceTicks,
                BrokenBy = 255,
                BrokenTick = -1
            });
        }

        /// <summary>
        /// The one answer both the command and the war screen use: whether these terms would be signed now, and the
        /// score and demand behind that answer. The war score is the argument on the table, not only the other
        /// side's feelings; nobody hands over land or money on the first day of a war.
        /// </summary>
        public static bool WouldAcceptTerms(Simulation simulation, NationState offerer, NationState target,
            PeaceTerm term, int tribute, int cede, out int score, out int demand)
        {
            WorldState world = simulation.World;
            War war = world.FindWar(offerer.Id, target.Id);
            score = WarScore.For(simulation, war, offerer.Id);
            demand = WarScore.Demand(simulation, war, term, cede);
            // how the other side reads the same war, and how tired its people are: the two facts that decide a peace
            int theirScore = 100 - score;
            int tired = target.WarExhaustion;
            if (term == PeaceTerm.Truce)
            {
                // a nation that thinks it is winning and is not tired will not pause; one that has lost ground will
                if (theirScore >= 65 && tired < 30) return false;
                return score >= 15 || tired >= 30;
            }
            // nobody hands over land or money on the first day, whatever the two countries' sizes say
            if (term == PeaceTerm.White) return score >= demand || tired >= 40;
            if (term == PeaceTerm.Tribute) return score >= demand || (score >= 10 && tired >= 40);
            return score >= demand;
        }

        public static void SignPeace(Simulation simulation, byte a, byte b, PeaceTerm term = PeaceTerm.White, int province = -1)
        {
            WorldState world = simulation.World;
            NationState first = world.Nation(a);
            NationState second = world.Nation(b);
            if (first != null && first.AtWarWith.Remove(b)) Politics.FactionSystem.OnPeaceMade(first);
            if (second != null && second.AtWarWith.Remove(a)) Politics.FactionSystem.OnPeaceMade(second);
            War ended = world.FindWar(a, b);
            if (ended != null) ended.EndTick = world.Tick;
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
            world.Events.Append(new SimEvent(world.Tick, EventType.PeaceSigned, a, b, province, -1, (int)term, -1, Visibility.Public));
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
        public const long TruceTicks = 24 * 30 * 6;  // six months of ceasefire, then the war can be declared again
    }
}
