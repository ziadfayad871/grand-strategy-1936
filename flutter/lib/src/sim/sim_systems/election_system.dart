// Port of src/GrandStrategy.Sim/Simulation/ElectionSystem.cs.
import '../../core/deterministic_random.dart';
import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/parties.dart';

class ElectionSystem {
  static const int termTicks = 4 * 12 * 30 * 24;
  static const int turnoutCost = 20;
  static const int _maxTick = 0x7fffffffffffffff;

  static void seed(WorldState world, NationState nation, DeterministicRandom rng) {
    final int ruling = rng.nextInt(0, Parties.count);
    nation.rulingParty = ruling & 0xFF;
    final List<int> share = List<int>.filled(Parties.count, 0);
    share[ruling] = 60;
    int remaining = 40;
    for (int party = 0; party < Parties.count; party++) {
      if (party == ruling) continue;
      int value = remaining > 12 ? rng.nextInt(6, remaining - 6) : remaining ~/ 2;
      if (value < 3) value = 3;
      if (value > remaining) value = remaining;
      share[party] = value & 0xFF;
      remaining -= value;
    }
    if (remaining > 0) share[ruling] += remaining & 0xFF;
    nation.partyShare = share;
    nation.nextElectionTick = nation.government == Government.republic ? world.tick + termTicks : _maxTick;
  }

  static void hold(Simulation simulation, NationState nation) {
    final WorldState world = simulation.world;
    if (nation.government != Government.republic) return;

    int unrest = 0, held = 0;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller != nation.id) continue;
      unrest += world.provinces[i].unrest;
      held++;
    }
    final int averageUnrest = held > 0 ? unrest ~/ held : 0;
    final int mood = nation.stability - averageUnrest - (nation.warExhaustion ~/ 2);
    final List<int> raw = List<int>.filled(4, 0);
    for (int party = 0; party < 4; party++) {
      final int baseShare = nation.partyShare[party];
      final int pull = party == nation.rulingParty ? mood ~/ 2 : (-mood) ~/ 3;
      final int value = baseShare + pull + simulation.rng.nextInt(-6, 7);
      raw[party] = value > 2 ? value : 2;
    }
    int total = 0;
    for (int party = 0; party < 4; party++) {
      total += raw[party];
    }
    int running = 0, largest = 0;
    for (int party = 0; party < 4; party++) {
      final int share = party == 3 ? 100 - running : (raw[party] * 100) ~/ (total > 1 ? total : 1);
      nation.partyShare[party] = share < 0 ? 0 : (share > 100 ? 100 : share);
      running += share;
      if (nation.partyShare[party] > nation.partyShare[largest]) largest = party;
    }
    final bool changed = largest != nation.rulingParty;
    nation.rulingParty = largest & 0xFF;
    final int stability = nation.stability + (changed ? -2 : 3);
    nation.stability = stability < 0 ? 0 : (stability > 100 ? 100 : stability);
    nation.nextElectionTick = world.tick + termTicks;
    world.events.append(SimEvent(world.tick, EventType.electionHeld, nation.id, nation.id, -1, -1, largest,
        changed ? 1 : 0, Visibility.publicAll));
  }

  static CommandResult callEarly(Simulation simulation, SimCommand command, NationState? nation) {
    if (nation == null) return CommandResult(CommandOutcome.rejectedInvalidActor, command);
    if (nation.government != Government.republic) {
      return CommandResult(CommandOutcome.rejectedNotAllowed, command);
    }
    if (nation.treasury < turnoutCost) {
      return CommandResult(CommandOutcome.rejectedInsufficientFunds, command);
    }
    nation.treasury -= turnoutCost;
    nation.stability = (nation.stability - 2) < 0 ? 0 : nation.stability - 2;
    hold(simulation, nation);
    return CommandResult(CommandOutcome.accepted, command);
  }

  static void step(Simulation simulation, NationState nation) {
    final WorldState world = simulation.world;
    if (nation.government != Government.republic) return;
    if (nation.nextElectionTick == _maxTick || world.tick < nation.nextElectionTick) return;
    hold(simulation, nation);
  }
}
