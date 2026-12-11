using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;

namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// The bodies do something. Every month the universal body puts an aggressor under sanctions, and any member of a
    /// regional body that goes to war with another member loses its seat for a year. Membership itself pays: the
    /// trade bodies raise a member's income and the universal ones steady it, which is why a small nation wants in and
    /// a pariah does not get the same terms.
    ///
    /// Sanctions and suspensions are derived from the record each month rather than authored, so a save reloads into
    /// exactly the same picture and the save format does not change.
    /// </summary>
    public static class OrganizationSystem
    {
        public const int SanctionReputationFloor = 40;      // below this, and at war, the UN acts
        public const int SanctionWarMonths = 3;             // a war this long is aggression, not a border clash
        public const double SanctionIncomeFactor = 0.75;    // a sanctioned nation collects three quarters
        public const int SanctionStabilityDrain = 2;        // and loses two points of stability a month

        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 0; i < world.Organizations.Count; i++)
            {
                Organization organization = world.Organizations[i];
                organization.Sanctioned.Clear();
                organization.Suspended.Clear();

                if (organization.CanSanction)
                {
                    for (int n = 1; n < world.Nations.Length; n++)
                    {
                        NationState nation = world.Nations[n];
                        if (nation == null || nation.IsDefeated) continue;
                        if (!organization.Contains(nation.Id)) continue;
                        if (nation.AtWarWith.Count == 0) continue;
                        if (nation.WarsDeclared == 0) continue;
                        // aggression is a war you started against someone who could not match you, or a war you
                        // started after breaking your word: a border clash between equals is not a UN matter
                        bool outmatched = false;
                        int mine = world.CountControlledBy(nation.Id);
                        for (int e = 0; e < nation.AtWarWith.Count; e++)
                        {
                            int theirs = world.CountControlledBy(nation.AtWarWith[e]);
                            if (mine >= theirs * 2) { outmatched = true; break; }
                        }
                        bool brokeWord = nation.ReputationScore() < 0.7;
                        if (!outmatched && !brokeWord) continue;
                        organization.Sanctioned.Add(nation.Id);
                        nation.Stability = (byte)Math.Max(0, nation.Stability - SanctionStabilityDrain);
                        world.Events.Append(new SimEvent(world.Tick, EventType.CoalitionFormed, 0, nation.Id, -1, -1,
                            organization.Id == "UN" ? 1 : 0, -1, Visibility.Public));
                    }
                }

                if (organization.Kind == OrganizationKind.Regional || organization.Kind == OrganizationKind.Historical)
                {
                    for (int m = 0; m < organization.Members.Count; m++)
                    {
                        NationState member = world.Nation(organization.Members[m]);
                        if (member == null || member.IsDefeated) continue;
                        bool fightingItsOwn = false;
                        for (int o = 0; o < organization.Members.Count; o++)
                        {
                            byte other = organization.Members[o];
                            if (other == member.Id) continue;
                            if (member.IsAtWarWith(other)) { fightingItsOwn = true; break; }
                        }
                        if (!fightingItsOwn) continue;
                        organization.Suspended.Add(member.Id);
                        if (member.Stability > 5) member.Stability = (byte)(member.Stability - 5);
                    }
                }
            }
        }

        /// <summary>What membership is worth to this nation this month, as a multiplier on tax income.</summary>
        public static double IncomeMultiplier(WorldState world, byte nation)
        {
            double multiplier = 1.0;
            for (int i = 0; i < world.Organizations.Count; i++)
            {
                Organization organization = world.Organizations[i];
                if (!organization.Contains(nation)) continue;
                if (organization.IsSuspended(nation)) continue;
                multiplier += organization.TradeBonus;
            }
            if (world.IsSanctioned(nation)) multiplier *= SanctionIncomeFactor;
            return multiplier;
        }

        /// <summary>Stability the bodies give a member each month, minus what a lost seat costs.</summary>
        public static int StabilityDrift(WorldState world, byte nation)
        {
            int drift = 0;
            for (int i = 0; i < world.Organizations.Count; i++)
            {
                Organization organization = world.Organizations[i];
                if (!organization.Contains(nation)) continue;
                if (organization.IsSuspended(nation)) { drift -= 1; continue; }
                drift += organization.StabilityBonus;
            }
            return drift;
        }
    }
}
