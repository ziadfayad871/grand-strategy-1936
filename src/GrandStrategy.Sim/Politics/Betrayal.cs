using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Politics
{
    /// <summary>
    /// Characters and betrayal. A minister or a general whose loyalty runs out does not just sulk: he takes an
    /// offer. A general goes over to the enemy with the army he commands, a minister sells what he knows and walks
    /// out, and both leave the country weaker than the numbers said it was. Loyalty is bought back with money, which
    /// is the player's only lever here and a real cost.
    /// </summary>
    public static class Betrayal
    {
        public const int LoyaltyToListen = 20;      // below this an offer is worth hearing
        public const int LoyaltyToLeave = 10;       // below this the offer is taken
        public const double DefectChance = 0.06;    // per month, once the man is that far gone
        public const int GiftCost = 40;             // treasury for one gift
        public const int GiftLoyalty = 12;
        public const int MinisterTreasuryLoss = 4;  // percent of the treasury a departing minister takes with him
        public const int MinisterStabilityLoss = 5;
        public const int GeneralStabilityLoss = 8;

        /// <summary>Monthly: loyalty drifts with how the war is going, and the men at the bottom take offers.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation == null || nation.IsDefeated) continue;
                bool underPressure = nation.WarExhaustion > 40 || nation.Stability < 40;

                for (int g = 0; g < world.Generals.Count; g++)
                {
                    General general = world.Generals[g];
                    if (general.Nation != nation.Id) continue;
                    if (!underPressure && general.Loyalty < 100 && simulation.Rng.NextDouble() < 0.35)
                        general.Loyalty++;
                    if (general.Loyalty > LoyaltyToLeave) continue;
                    if (nation.AtWarWith.Count == 0) continue;
                    if (simulation.Rng.NextDouble() >= DefectChance) continue;
                    Defect(simulation, nation, general);
                }

                for (int m = 0; m < nation.Ministers.Length; m++)
                {
                    Minister minister = nation.Ministers[m];
                    if (minister == null || minister.Loyalty > LoyaltyToLeave) continue;
                    if (simulation.Rng.NextDouble() >= DefectChance) continue;
                    SellOut(world, nation, m);
                }
            }
        }

        /// <summary>A general takes his army over to the enemy he is fighting.</summary>
        private static void Defect(Simulation simulation, NationState nation, General general)
        {
            WorldState world = simulation.World;
            byte enemy = nation.AtWarWith[0];
            Army army = null;
            for (int a = 0; a < world.Armies.Count; a++)
            {
                if (world.Armies[a].GeneralId != general.Id) continue;
                army = world.Armies[a];
                break;
            }
            general.Nation = enemy;
            general.Loyalty = 60;
            general.Refused = false;
            if (army != null)
            {
                army.Nation = enemy;
                army.Strength = Math.Max(1, army.Strength - army.Strength / 5);   // some of the men stay home
                nation.ArmyIds.Remove(army.Id);
                NationState receiver = world.Nation(enemy);
                if (receiver != null) receiver.ArmyIds.Add(army.Id);
            }
            nation.Stability = (byte)Math.Max(0, nation.Stability - GeneralStabilityLoss);
            world.Events.Append(new SimEvent(world.Tick, EventType.GeneralDefected, nation.Id, enemy, -1, -1,
                general.Id, -1, Visibility.Public));
        }

        /// <summary>A minister sells what he knows and leaves: the treasury and the country both feel it.</summary>
        private static void SellOut(WorldState world, NationState nation, int portfolio)
        {
            int loss = Math.Max(10, nation.Treasury * MinisterTreasuryLoss / 100);
            nation.Treasury = Math.Max(0, nation.Treasury - loss);
            nation.Stability = (byte)Math.Max(0, nation.Stability - MinisterStabilityLoss);
            // the seat is filled again by someone who starts out loyal but knows the job less well
            nation.Ministers[portfolio] = new Minister((byte)Math.Max(20, nation.Ministers[portfolio].Competence - 15), 55);
            world.Events.Append(new SimEvent(world.Tick, EventType.MinisterDefected, nation.Id, 0, -1, -1,
                portfolio, -1, Visibility.For(nation.Id)));
        }

        /// <summary>The player's lever: a gift buys loyalty back, and it costs real money.</summary>
        public static CommandResult Gift(Simulation simulation, SimCommand command, NationState actor)
        {
            if (actor == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            if (actor.Treasury < GiftCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            if (command.Amount == 1)
            {
                if (command.TextId < 0 || command.TextId >= actor.Ministers.Length)
                    return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                Minister minister = actor.Ministers[command.TextId];
                minister.Loyalty = (byte)Math.Min(100, minister.Loyalty + GiftLoyalty);
            }
            else if (command.Amount == 2)
            {
                General general = null;
                for (int g = 0; g < simulation.World.Generals.Count; g++)
                    if (simulation.World.Generals[g].Id == command.TextId) { general = simulation.World.Generals[g]; break; }
                if (general == null || general.Nation != actor.Id)
                    return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                general.Loyalty = (byte)Math.Min(100, general.Loyalty + GiftLoyalty);
                general.Refused = false;
            }
            else return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            actor.Treasury -= GiftCost;
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>How many characters of this nation are close enough to the edge to matter.</summary>
        public static int AtRisk(WorldState world, byte nation)
        {
            int count = 0;
            NationState state = world.Nation(nation);
            if (state == null) return 0;
            for (int m = 0; m < state.Ministers.Length; m++)
                if (state.Ministers[m] != null && state.Ministers[m].Loyalty <= LoyaltyToListen) count++;
            for (int g = 0; g < world.Generals.Count; g++)
                if (world.Generals[g].Nation == nation && world.Generals[g].Loyalty <= LoyaltyToListen) count++;
            return count;
        }
    }
}
