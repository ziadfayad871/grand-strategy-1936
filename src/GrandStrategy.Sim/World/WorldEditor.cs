using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;

namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// The world editor. It changes the world the simulation runs on, not a picture of it: a province that changes
    /// hands here is owned, controlled and counted by the new nation the very next tick, and the change is in the
    /// province's memory and in the save like any other.
    /// </summary>
    public static class WorldEditor
    {
        public const int MaxPopulation = 200000;   // thousands
        public const int MaxWealth = 100;

        /// <summary>Moves one province to another nation, owner and controller both.</summary>
        public static CommandResult SetOwner(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            if (command.ProvinceId < 0 || command.ProvinceId >= world.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (command.Amount <= 0 || command.Amount >= world.Nations.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            NationState newOwner = world.Nation((byte)command.Amount);
            if (newOwner == null || newOwner.IsDefeated)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);

            ProvinceState province = world.Provinces[command.ProvinceId];
            byte oldOwner = province.Owner;
            if (oldOwner == newOwner.Id) return new CommandResult(CommandOutcome.Accepted, command);

            province.Owner = newOwner.Id;
            province.Controller = newOwner.Id;
            province.OccupiedFrom = newOwner.Id;
            province.OccupiedSince = -1;
            province.Memory.Add(new ProvinceMemoryEntry(world.Tick, ProvinceMemoryKind.Occupied, newOwner.Id, oldOwner, province.Id));
            world.Events.Append(new SimEvent(world.Tick, EventType.ProvinceOccupied, newOwner.Id, oldOwner, province.Id, -1,
                province.Population, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Sets a province's people and its wealth: what the editor is for when the world is being built.</summary>
        public static CommandResult SetStats(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            if (command.ProvinceId < 0 || command.ProvinceId >= world.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = world.Provinces[command.ProvinceId];
            if (command.TextId < 0 || command.TextId > MaxPopulation)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (command.Amount < 0 || command.Amount > MaxWealth)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);

            if (command.TextId > 0) province.Population = command.TextId;
            province.Wealth = command.Amount;
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
