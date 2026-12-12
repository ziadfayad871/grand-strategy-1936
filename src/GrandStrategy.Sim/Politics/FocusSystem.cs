using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Politics
{
    /// <summary>
    /// A focus is a promise the country spends months on: one at a time, paid for when it lands, and a path has to be
    /// walked in order. Everything it pays in is something the simulation already counts.
    /// </summary>
    public static class FocusSystem
    {
        public const int ProgressPerMonth = 34;   // three months to finish a three-month focus

        public static bool IsDone(NationState nation, int id)
        {
            return (nation.FocusesDone & (1 << id)) != 0;
        }

        public static bool CanStart(NationState nation, Focus focus, out string reasonArabic)
        {
            reasonArabic = "";
            if (focus == null) { reasonArabic = "مفيش تركيز بالرقم ده"; return false; }
            if (IsDone(nation, focus.Id)) { reasonArabic = "التركيز ده خلص خلاص"; return false; }
            if (nation.FocusId == focus.Id) { reasonArabic = "ده التركيز الشغال دلوقتي"; return false; }
            if (nation.FocusId != 0) { reasonArabic = "فيه تركيز شغال، لازم يخلص الأول"; return false; }
            if (focus.Requires != 0 && !IsDone(nation, focus.Requires))
            {
                Focus before = FocusTree.ById(focus.Requires);
                reasonArabic = "لازم " + (before != null ? before.NameAr : "التركيز اللي قبله") + " الأول";
                return false;
            }
            return true;
        }

        public static CommandResult Start(Simulation simulation, SimCommand command, NationState actor)
        {
            Focus focus = FocusTree.ById(command.TextId);
            string reason;
            if (!CanStart(actor, focus, out reason))
                return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            actor.FocusId = focus.Id;
            actor.FocusProgress = 0;
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Monthly: the running focus moves on, and when it lands the country gets what it promised.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation == null || nation.IsDefeated) continue;
                if (nation.FocusId == 0) continue;
                Focus focus = FocusTree.ById(nation.FocusId);
                if (focus == null) { nation.FocusId = 0; nation.FocusProgress = 0; continue; }
                int progress = nation.FocusProgress + ProgressPerMonth;
                if (progress < 100) { nation.FocusProgress = (byte)progress; continue; }

                nation.FocusProgress = 0;
                nation.FocusId = 0;
                nation.FocusesDone |= 1 << focus.Id;
                Apply(world, nation, focus);
                world.Events.Append(new SimEvent(world.Tick, EventType.FocusCompleted, nation.Id, 0, -1, -1,
                    focus.Id, -1, Visibility.Public));
            }
        }

        private static void Apply(WorldState world, NationState nation, Focus focus)
        {
            if (focus.Treasury != 0) nation.Treasury += focus.Treasury;
            if (focus.Manpower != 0) nation.Manpower += focus.Manpower;
            if (focus.Weapons != 0) nation.Weapons += focus.Weapons;
            if (focus.Stability != 0) nation.Stability = (byte)Math.Min(100, nation.Stability + focus.Stability);
            if (focus.Research != 0) nation.ResearchProgress += focus.Research;
            if (focus.ArmyMorale != 0 || focus.ArmyStrength != 0)
            {
                for (int a = 0; a < world.Armies.Count; a++)
                {
                    Army army = world.Armies[a];
                    if (army.Nation != nation.Id) continue;
                    if (focus.ArmyMorale != 0) army.Morale = (byte)Math.Min(100, army.Morale + focus.ArmyMorale);
                    if (focus.ArmyStrength != 0) army.Strength += focus.ArmyStrength;
                }
            }
            if (focus.Relation != 0)
            {
                for (int o = 1; o < world.Nations.Length; o++)
                {
                    NationState other = world.Nations[o];
                    if (other == null || other.Id == nation.Id || other.IsDefeated) continue;
                    world.SetRelation(nation.Id, other.Id, world.Relation(nation.Id, other.Id) + focus.Relation);
                }
            }
        }
    }
}
