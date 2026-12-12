using System;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    /// <summary>
    /// An alliance holds while it is worth holding. A member that is many times stronger than a partner who is
    /// losing a war, tired, and disliked does not stay in the bloc: it walks out, keeps its own army, and the
    /// partner is left holding a war it thought it had allies for. The risk is a number the player can read before
    /// it happens, worked out from the two nations' own armies, exhaustion and grievances.
    /// </summary>
    public static class AllyBetrayal
    {
        public const int RiskToLeave = 70;      // this far gone, the member starts looking for the door
        public const double LeaveChance = 0.25; // per month once the risk is that high

        /// <summary>All the ground an army stands on: men and provinces, the two things a partner counts.</summary>
        public static int Strength(WorldState world, byte nation)
        {
            int strength = 0;
            for (int i = 0; i < world.Armies.Count; i++)
                if (world.Armies[i].Nation == nation) strength += world.Armies[i].Strength;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == nation) strength += 10;
            return strength;
        }

        /// <summary>How close a member is to walking out on this partner, 0 to 100.</summary>
        public static int Risk(WorldState world, byte member, byte partner)
        {
            NationState self = world.Nation(member);
            NationState other = world.Nation(partner);
            if (self == null || other == null || self.Id == other.Id) return 0;
            int mine = Strength(world, member);
            int theirs = Math.Max(1, Strength(world, partner));
            int risk = 0;
            if (mine >= theirs * 2) risk += 25;
            if (mine >= theirs * 3) risk += 20;
            risk += other.WarExhaustion / 2;                 // a partner losing a war is a liability
            risk += other.Grievances[member] / 4;            // and one that has annoyed you is no loss
            if (other.IsAlliedWith(member)) risk -= 10;
            if (risk < 0) risk = 0;
            if (risk > 100) risk = 100;
            return risk;
        }

        /// <summary>Monthly: a member whose partner has become a liability leaves the bloc and says so.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int a = 0; a < world.Alliances.Count; a++)
            {
                Alliance alliance = world.Alliances[a];
                if (alliance.Members.Count < 2) continue;
                for (int m = alliance.Members.Count - 1; m >= 0; m--)
                {
                    byte member = alliance.Members[m];
                    NationState self = world.Nation(member);
                    if (self == null || self.IsDefeated) continue;
                    byte weakest = 0;
                    int worst = 0;
                    for (int o = 0; o < alliance.Members.Count; o++)
                    {
                        byte partner = alliance.Members[o];
                        if (partner == member) continue;
                        int risk = Risk(world, member, partner);
                        if (risk <= worst) continue;
                        worst = risk;
                        weakest = partner;
                    }
                    if (weakest == 0 || worst < RiskToLeave) continue;
                    if (simulation.Rng.NextDouble() >= LeaveChance) continue;

                    alliance.Members.Remove(member);
                    self.Allies.Remove(weakest);
                    NationState left = world.Nation(weakest);
                    if (left != null) left.Allies.Remove(member);
                    self.ReputationLoss();
                    if (left != null)
                        left.Grievances[member] = (byte)Math.Min(255, left.Grievances[member] + 40);
                    world.Events.Append(new SimEvent(world.Tick, EventType.AllianceBroken, member, weakest, -1, -1,
                        worst, -1, Visibility.Public));
                    break;
                }
            }
        }
    }
}
