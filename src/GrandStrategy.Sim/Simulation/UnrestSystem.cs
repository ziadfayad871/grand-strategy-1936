using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Politics
{
    /// <summary>
    /// The street. A province left at high unrest boils over into a riot, and a country that is both unstable and
    /// restless can lose the province outright. The player's answer is money and police, not a menu toggle.
    /// </summary>
    public static class UnrestSystem
    {
        public const int RiotThreshold = 70;
        public const int RevolutionThreshold = 85;
        public const int SuppressCost = 15;
        public const int SuppressAmount = 20;
        public const int RiotUnrestGain = 5;
        public const int RiotStabilityHit = 1;
        public const int MartialStabilityCost = 1;

        public static void Daily(GrandStrategy.Sim.Engine.Simulation simulation)
        {
            WorldState world = simulation.World;
            if (world.Tick % 24 != 0) return;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller == 0) continue;
                if (province.Unrest < RiotThreshold) continue;
                NationState owner = world.Nation(province.Controller);
                if (owner == null) continue;
                if (simulation.Rng.NextDouble() < 0.02)
                {
                    province.Unrest = (byte)Math.Min(100, province.Unrest + RiotUnrestGain);
                    owner.Stability = (byte)Math.Max(0, owner.Stability - RiotStabilityHit);
                    world.Events.Append(new SimEvent(world.Tick, EventType.Riot, owner.Id, owner.Id, i, -1, province.Unrest, -1, Visibility.Public));
                }
                // a province that stays at the boil in a country that has already lost control goes its own way
                if (province.Unrest >= RevolutionThreshold && owner.Stability <= 20 && simulation.Rng.NextDouble() < 0.005)
                {
                    province.Controller = 0;
                    province.Unrest = 100;
                    world.Events.Append(new SimEvent(world.Tick, EventType.Revolution, owner.Id, 0, i, -1, owner.Stability, -1, Visibility.Public));
                }
            }
        }

        /// <summary>Send the police: money out of the treasury, unrest down in that province, and the street notices.</summary>
        public static CommandResult Suppress(GrandStrategy.Sim.Engine.Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState nation = world.Nation(actor);
            if (nation == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            int provinceId = command.ProvinceId;
            if (provinceId < 0 || provinceId >= world.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = world.Provinces[provinceId];
            if (province.Controller != actor) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (nation.Treasury < SuppressCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            nation.Treasury -= SuppressCost;
            province.Unrest = (byte)Math.Max(0, province.Unrest - SuppressAmount);
            nation.Stability = (byte)Math.Max(0, nation.Stability - MartialStabilityCost);
            world.Events.Append(new SimEvent(world.Tick, EventType.UnrestSuppressed, actor, actor, provinceId, -1, province.Unrest, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
