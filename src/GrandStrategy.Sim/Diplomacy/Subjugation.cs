using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>
    /// When a war has gone badly enough, the winner asks the loser to submit instead of grinding it out. Against
    /// another machine that is settled at once; against a person it becomes a demand they answer, because losing
    /// your independence is not something to do to someone silently.
    /// </summary>
    public static class Subjugation
    {
        /// <summary>How much bigger the winner must be, and how worn down the loser must be, before it asks.</summary>
        public const int ProvinceRatioPercent = 150;
        public const int ExhaustionNeeded = 40;
        /// <summary>How long a person has to answer a demand before it lapses. A month of game time.</summary>
        public const long DemandWindowTicks = 24L * 30L;

        public static bool WouldDemand(WorldState world, NationState demander, NationState target)
        {
            if (demander == null || target == null) return false;
            if (target.Subject != SubjectKind.Independent || target.Overlord != Subjects.NoOverlord) return false;
            if (!demander.IsAtWarWith(target.Id)) return false;
            if (demander.Treasury < Subjects.DemandCost) return false;
            int mine = world.CountControlledBy(demander.Id);
            int theirs = world.CountControlledBy(target.Id);
            if (theirs <= 0) return false;
            if (mine * 100 < theirs * ProvinceRatioPercent) return false;
            return target.WarExhaustion >= ExhaustionNeeded;
        }

        /// <summary>Run once a month for every machine nation: ask a beaten enemy to submit.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState demander = world.Nations[i];
                if (demander.IsDefeated || demander.Id == world.PlayerNation) continue;
                if (demander.IsHumanControlled && !demander.IsAway) continue;
                for (int w = 0; w < demander.AtWarWith.Count; w++)
                {
                    NationState target = world.Nation(demander.AtWarWith[w]);
                    if (!WouldDemand(world, demander, target)) continue;
                    if (target.Id == world.PlayerNation)
                    {
                        // a person gets asked, not told: the demand waits for their answer
                        if (target.PendingDemandFrom != Subjects.NoOverlord) break;
                        target.PendingDemandFrom = demander.Id;
                        target.DemandExpiresTick = world.Tick + DemandWindowTicks;
                        world.Events.Append(new SimEvent(world.Tick, EventType.SubmissionDemanded, demander.Id,
                            target.Id, -1, -1, (int)SubjectKind.Vassal, -1, Visibility.Public));
                        break;
                    }
                    // called directly rather than through Apply: this runs inside the monthly systems, and
                    // re-entering the command loop from there would cut the month short for everyone else
                    DiplomacySystem.DemandSubmission(simulation, new SimCommand(CommandType.DemandSubmission,
                        demander.Id, world.Tick, target.Id, -1, -1, (int)SubjectKind.Vassal), demander);
                    break;
                }
            }
        }

        /// <summary>A machine nation that is losing a war offers the player a white peace, once, and waits a month
        /// for the answer. It does not do this while it is winning.</summary>
        public static void OfferPeaceToPlayer(Simulation simulation)
        {
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            if (player == null || player.PendingPeaceFrom != Subjects.NoOverlord) return;
            if (player.PendingDemandFrom != Subjects.NoOverlord) return;
            for (int w = 0; w < player.AtWarWith.Count; w++)
            {
                NationState enemy = world.Nation(player.AtWarWith[w]);
                if (enemy == null || enemy.IsDefeated) continue;
                if (enemy.IsHumanControlled && !enemy.IsAway) continue;
                if (enemy.WarExhaustion < 50) continue;
                int mine = world.CountControlledBy(player.Id);
                int theirs = world.CountControlledBy(enemy.Id);
                if (theirs > mine) continue;   // it is not losing, so it does not ask
                player.PendingPeaceFrom = enemy.Id;
                player.PeaceExpiresTick = world.Tick + PeaceTerms.OfferWindowTicks;
                world.Events.Append(new SimEvent(world.Tick, EventType.PeaceOffered, enemy.Id, player.Id, -1, -1,
                    (int)PeaceTerm.White, -1, Visibility.Public));
                return;
            }
        }

        /// <summary>An unanswered peace offer lapses like a demand does.</summary>
        public static void ExpirePeaceOffers(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.PendingPeaceFrom == Subjects.NoOverlord) continue;
                if (nation.PeaceExpiresTick <= 0 || world.Tick < nation.PeaceExpiresTick) continue;
                nation.PendingPeaceFrom = Subjects.NoOverlord;
                nation.PeaceExpiresTick = 0;
                world.Events.Append(new SimEvent(world.Tick, EventType.PeaceRefused, 0, nation.Id, -1, -1, 0, -1,
                    Visibility.For(nation.Id)));
            }
        }

        /// <summary>An unanswered demand lapses. The demander treats silence as a refusal: the grievance stays,
        /// but the offer is gone and the war carries on.</summary>
        public static void ExpireDemands(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.PendingDemandFrom == Subjects.NoOverlord) continue;
                if (nation.DemandExpiresTick <= 0 || world.Tick < nation.DemandExpiresTick) continue;
                NationState demander = world.Nation(nation.PendingDemandFrom);
                nation.PendingDemandFrom = Subjects.NoOverlord;
                nation.DemandExpiresTick = 0;
                if (demander != null && !demander.IsDefeated)
                    demander.Grievances[nation.Id] = (byte)Math.Min(255, demander.Grievances[nation.Id] + 40);
                world.Events.Append(new SimEvent(world.Tick, EventType.SubmissionExpired, demander == null ? (byte)0 : demander.Id,
                    nation.Id, -1, -1, 0, -1, Visibility.Public));
            }
        }

        /// <summary>A good foreign minister cools the grudges its own country carries: a point a month toward
        /// everyone, two at the top of the range. It is applied to the player's nation only: the machine brains
        /// score their targets off grievance, so quietly editing their numbers would change their wars behind the
        /// player's back rather than giving the player a lever.</summary>
        public static void DecayGrievances(WorldState world)
        {
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated) continue;
                if (nation.Id != world.PlayerNation && !nation.IsHumanControlled) continue;
                Minister foreign = nation.Ministers[3];
                if (foreign == null || foreign.Competence < 65) continue;
                int drop = foreign.Competence >= 85 ? 2 : 1;
                for (int g = 0; g < nation.Grievances.Length; g++)
                {
                    if (nation.Grievances[g] == 0) continue;
                    nation.Grievances[g] = (byte)Math.Max(0, nation.Grievances[g] - drop);
                }
            }
        }
    }
}
