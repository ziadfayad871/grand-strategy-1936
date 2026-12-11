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
                        world.Events.Append(new SimEvent(world.Tick, EventType.SubmissionDemanded, demander.Id,
                            target.Id, -1, -1, (int)SubjectKind.Vassal, -1, Visibility.Public));
                        break;
                    }
                    simulation.Apply(new SimCommand(CommandType.DemandSubmission, demander.Id, world.Tick,
                        target.Id, -1, -1, (int)SubjectKind.Vassal));
                    break;
                }
            }
        }

        /// <summary>A good foreign minister cools old grudges: every nation with a competent one sheds a point of
        /// grievance a month toward everyone, two at the top of the range.</summary>
        public static void DecayGrievances(WorldState world)
        {
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated) continue;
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
