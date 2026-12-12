using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Diplomacy
{
    public enum SpyMission : byte
    {
        Scout = 0,
        Sabotage = 1,
        Incite = 2
    }

    /// <summary>
    /// Covert work: funding rebels inside another country, and spies who either bring something back or get caught.
    /// A caught spy is a public event; a successful one is only visible to the nation that paid for it.
    /// </summary>
    public static class EspionageSystem
    {
        public const int MissionCost = 15;
        public static CommandResult FundRebels(Simulation simulation, SimCommand command, NationState actor)
        {
            const int cost = 25;
            WorldState world = simulation.World;
            if (command.ProvinceId < 0 || command.ProvinceId >= world.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = world.Provinces[command.ProvinceId];
            if (province.Controller == actor.Id) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < cost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            actor.Treasury -= cost;
            province.Unrest = (byte)Math.Min(100, province.Unrest + 25);
            world.Events.Append(new SimEvent(world.Tick, EventType.RebelFunded, actor.Id, province.Controller, province.Id, -1,
                province.Unrest, -1, Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public static CommandResult RunMission(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            int provinceId = command.ProvinceId;
            if (provinceId == -1 && command.TargetNation != 0)
            {
                NationState target = world.Nation(command.TargetNation);
                if (target == null || target.Id == actor.Id)
                    return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                provinceId = target.CapitalProvince;
                if (provinceId < 0 || provinceId >= world.Provinces.Length || world.Provinces[provinceId].Controller != target.Id)
                {
                    provinceId = -1;
                    for (int i = 0; i < world.Provinces.Length; i++)
                        if (world.Provinces[i].Controller == target.Id) { provinceId = i; break; }
                }
            }
            if (provinceId < 0 || provinceId >= world.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = world.Provinces[provinceId];
            if (province.Controller == actor.Id) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < MissionCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= MissionCost;

            SpyMission mission = (SpyMission)Math.Max(0, Math.Min(2, command.TextId));
            double successChance = 0.35 + actor.Stability / 300.0;
            bool success = simulation.Rng.NextDouble() < successChance;

            if (!success)
            {
                actor.Stability = (byte)Math.Max(0, actor.Stability - 3);

                world.Events.Append(new SimEvent(world.Tick, EventType.SpyExposed, actor.Id, province.Controller, province.Id, -1,
                    (int)mission, -1, Visibility.Public));
                NationState victim = world.Nation(province.Controller);
                if (victim != null) victim.Grievances[actor.Id] = (byte)Math.Min(255, victim.Grievances[actor.Id] + 40);
                return new CommandResult(CommandOutcome.Accepted, command);
            }

            switch (mission)
            {
                case SpyMission.Sabotage:
                    province.Fortification = (byte)Math.Max(0, province.Fortification - 1);
                    break;
                case SpyMission.Incite:
                    province.Unrest = (byte)Math.Min(100, province.Unrest + 20);
                    break;
                default:
                    break; // scouting reveals army positions to the requester through the event visibility
            }
            world.Events.Append(new SimEvent(world.Tick, EventType.SpySucceeded, actor.Id, province.Controller, province.Id, -1,
                (int)mission, -1, Visibility.For(actor.Id)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
