using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>
    /// The central bank: one lever, the interest rate, and one consequence, inflation. A rate above the neutral
    /// point pulls prices down month by month and costs the country's growth; a rate below it lets prices run,
    /// and running prices eat the income the treasury actually collects. Both numbers are real state, read by the
    /// income calculation, not decoration on a screen.
    /// </summary>
    public static class CentralBank
    {
        public const byte NeutralRate = 8;
        public const int BaseInflation = 6;
        public const int DeficitInflation = 6;
        public const int InflationStep = 1;
        public const int HighInflation = 15;

        /// <summary>What the treasury actually keeps after prices move: 20% inflation is a tenth of the income.</summary>
        public static double IncomeMultiplier(WorldState world, byte nation)
        {
            NationState state = world.Nation(nation);
            if (state == null) return 1.0;
            double multiplier = 1.0 - state.Inflation / 200.0;
            return multiplier < 0.5 ? 0.5 : multiplier;
        }

        /// <summary>Monthly: inflation walks toward the target the rate and the deficit set, one point at a time.</summary>
        public static void Monthly(WorldState world)
        {
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation.IsDefeated) continue;
                int target = BaseInflation + (nation.Treasury < 0 ? DeficitInflation : 0) - (nation.InterestRate - NeutralRate);
                if (target < 0) target = 0;
                if (target > 40) target = 40;
                if (nation.Inflation < target) nation.Inflation = Math.Min(target, nation.Inflation + InflationStep);
                else if (nation.Inflation > target) nation.Inflation = Math.Max(target, nation.Inflation - InflationStep);
                nation.InflationHistory.Add(nation.Inflation);
                while (nation.InflationHistory.Count > 12) nation.InflationHistory.RemoveAt(0);
                // prices this high are felt on the street
                if (nation.Inflation > HighInflation)
                    nation.Stability = (byte)Math.Max(0, nation.Stability - 1);
            }
        }

        /// <summary>The player's one lever, in whole percent, from 0 to 20.</summary>
        public static CommandResult SetRate(Simulation simulation, SimCommand command, NationState actor)
        {
            if (actor == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            if (command.Amount < 0 || command.Amount > 20) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            actor.InterestRate = (byte)command.Amount;
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
