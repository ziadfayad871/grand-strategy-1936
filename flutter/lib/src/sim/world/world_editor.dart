// Port of src/GrandStrategy.Sim/World/WorldEditor.cs.
import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class WorldEditor {
  static const int maxPopulation = 200000;
  static const int maxWealth = 100;

  static CommandResult setOwner(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    if (command.provinceId < 0 || command.provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (command.amount <= 0 || command.amount >= world.nations.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final NationState? newOwner = world.nation(command.amount);
    if (newOwner == null || newOwner.isDefeated) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }

    final ProvinceState province = world.provinces[command.provinceId];
    final int oldOwner = province.owner;
    if (oldOwner == newOwner.id) return CommandResult(CommandOutcome.accepted, command);

    province.owner = newOwner.id;
    province.controller = newOwner.id;
    province.occupiedFrom = newOwner.id;
    province.occupiedSince = -1;
    province.memory.add(ProvinceMemoryEntry(
        world.tick, ProvinceMemoryKind.occupied, newOwner.id, oldOwner, province.id));
    world.events.append(SimEvent(world.tick, EventType.provinceOccupied, newOwner.id, oldOwner,
        province.id, -1, province.population, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static CommandResult setStats(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    if (command.provinceId < 0 || command.provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[command.provinceId];
    if (command.textId < 0 || command.textId > maxPopulation) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    if (command.amount < 0 || command.amount > maxWealth) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }

    if (command.textId > 0) province.population = command.textId;
    province.wealth = command.amount;
    return CommandResult(CommandOutcome.accepted, command);
  }
}
