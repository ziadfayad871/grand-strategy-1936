using System;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>
    /// Any nation that grows too powerful draws a coalition. It is a rule over state, not a scripted event:
    /// when one nation controls well over its share of the world, everyone with a grievance against it and every
    /// neighbour ends up on the same side, which is what stops a campaign from becoming easy after ten minutes.
    /// </summary>
    public static class Coalitions
    {
        /// <summary>A nation must hold this much ground before anyone calls it a threat.</summary>
        public const int CoalitionThresholdProvinces = 60;

        /// <summary>One coalition against the same nation this often, at most.</summary>
        private const long TargetCooldownTicks = 24L * 30 * 24;

        /// <summary>And one coalition in the whole world this often, so the campaign book does not fill with them.</summary>
        private const long WorldCooldownTicks = 24L * 30 * 6;

        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            int living = 0;
            for (int i = 1; i < world.Nations.Length; i++) if (!world.Nations[i].IsDefeated) living++;
            if (living < 3) return;

            int average = world.Provinces.Length / Math.Max(1, living);
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState giant = world.Nations[i];
                if (giant.IsDefeated) continue;
                int controlled = world.CountControlledBy(giant.Id);
                if (controlled < CoalitionThresholdProvinces) continue;
                if (controlled < average * 3) continue;
                if (HasRecentCoalition(world, giant.Id)) continue;
                if (HasAnyRecentCoalition(world)) continue;
                if (!IsThreatening(giant)) continue;

                int members = 0;
                for (int j = 1; j < world.Nations.Length; j++)
                {
                    if (j == giant.Id) continue;
                    NationState other = world.Nations[j];
                    if (other.IsDefeated) continue;
                    bool hostile = other.Grievances[giant.Id] >= 60 || giant.IsAtWarWith(other.Id) || Borders(simulation, giant.Id, other.Id);
                    if (!hostile) continue;
                    if (!other.Allies.Contains(giant.Id) && other.Id != giant.Id && !other.IsAtWarWith(giant.Id))
                    {
                        // a coalition partner joins the war on the side already fighting the giant
                        if (!other.AtWarWith.Contains(giant.Id)) other.AtWarWith.Add(giant.Id);
                        if (!giant.AtWarWith.Contains(other.Id)) giant.AtWarWith.Add(other.Id);
                    }
                    members++;
                }
                if (members < 3) continue;
                world.Events.Append(new SimEvent(world.Tick, EventType.CoalitionFormed, 0, giant.Id, -1, -1, members, -1, Visibility.Public));
            }
        }

        private static bool HasRecentCoalition(WorldState world, byte target)
        {
            for (int i = world.Events.Count - 1; i >= 0; i--)
            {
                SimEvent evt = world.Events[i];
                if (evt.Type != EventType.CoalitionFormed) continue;
                if (evt.Target != target) continue;
                return world.Tick - evt.Tick < TargetCooldownTicks;
            }
            return false;
        }

        private static bool HasAnyRecentCoalition(WorldState world)
        {
            for (int i = world.Events.Count - 1; i >= 0; i--)
            {
                SimEvent evt = world.Events[i];
                if (evt.Type != EventType.CoalitionFormed) continue;
                return world.Tick - evt.Tick < WorldCooldownTicks;
            }
            return false;
        }

        /// <summary>Size alone is not a threat: the nation has to have taken ground or be at war right now.</summary>
        private static bool IsThreatening(NationState nation)
        {
            return nation.ProvincesTaken > 0 || nation.AtWarWith.Count > 0 || nation.WarsDeclared >= 3;
        }

        private static bool Borders(Simulation simulation, byte a, byte b)
        {
            WorldState world = simulation.World;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Controller != a) continue;
                int[] neighbours = simulation.Map.Neighbors(p);
                for (int k = 0; k < neighbours.Length; k++)
                    if (world.Provinces[neighbours[k]].Controller == b) return true;
            }
            return false;
        }
    }
}
