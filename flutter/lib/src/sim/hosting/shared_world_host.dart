// Port of src/GrandStrategy.Sim/Hosting/SharedWorldHost.cs.
//
// One shared world, advanced on demand. Orders are persisted when they arrive and
// resolved at the next tick, with a cap per tick so one player cannot flood the
// world. A player who disconnects keeps executing their standing orders until
// they come back. This is the same simulation code the device runs.
import '../catch_up/catch_up_runner.dart';
import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class OrderTicket {
  OrderTicket(this.command, this.submittedTick, this.player);

  final SimCommand command;
  final int submittedTick;
  final String player;
}

class SharedWorldHost {
  SharedWorldHost(this.simulation);

  final Simulation simulation;
  int maxOrdersPerTick = 8;

  final List<OrderTicket> _pending = <OrderTicket>[];
  final Map<int, String> _claims = <int, String>{};

  Map<int, String> get claims => Map<int, String>.unmodifiable(_claims);

  List<OrderTicket> get pendingOrders => List<OrderTicket>.unmodifiable(_pending);

  /// A nation belongs to one player. The second claim is refused with a reason,
  /// and the nation is marked human from then on.
  bool claim(int nation, String player, List<String> reason) {
    reason.clear();
    final NationState? state = simulation.world.nation(nation);
    if (state == null || nation == 0) {
      reason.add('no such nation');
      return false;
    }
    if (_claims.containsKey(nation)) {
      reason.add('already claimed');
      return false;
    }
    _claims[nation] = player;
    state.isHumanControlled = true;
    state.isAway = false;
    simulation.world.events.append(SimEvent(
        simulation.world.tick, EventType.nationClaimed, nation, 0, -1, -1, nation, -1,
        Visibility.publicAll));
    return true;
  }

  void setAway(int nation, bool away) {
    final NationState? state = simulation.world.nation(nation);
    if (state == null) return;
    state.isAway = away;
  }

  /// Queue an order. It is persisted with the world and applied at the next tick.
  OrderTicket submit(int nation, SimCommand command, String player) {
    final OrderTicket ticket = OrderTicket(command, simulation.world.tick, player);
    _pending.add(ticket);
    return ticket;
  }

  int resolvePendingOrders() {
    int applied = 0;
    for (int i = 0; i < _pending.length && applied < maxOrdersPerTick; i++) {
      final OrderTicket ticket = _pending[i];
      final NationState? actor = simulation.world.nation(ticket.command.actor);
      if (actor == null || !actor.isHumanControlled) continue;
      final CommandResult result = simulation.apply(ticket.command);
      if (!result.accepted) continue;
      _pending.removeAt(i);
      i--;
      applied++;
    }
    return applied;
  }

  /// Advance the shared world to a tick, applying queued orders as it goes, and
  /// return what happened in the gap.
  CatchUpReport advanceTo(int targetTick, [int chunkTicks = 240]) {
    final WorldState world = simulation.world;
    final int from = world.tick;
    final CatchUpReport report = CatchUpReport()
      ..fromTick = from
      ..toTick = targetTick;
    if (targetTick <= from) return report;

    final int firstEvent = world.events.count;
    while (world.tick < targetTick) {
      resolvePendingOrders();
      final int next = targetTick < world.tick + (chunkTicks < 1 ? 1 : chunkTicks)
          ? targetTick
          : world.tick + (chunkTicks < 1 ? 1 : chunkTicks);
      simulation.advanceTo(next, false);
      world.lastCheckpointTick = world.tick;
      report.chunks++;
    }
    report.toTick = world.tick;
    for (int i = firstEvent; i < world.events.count; i++) {
      final SimEvent evt = world.events[i];
      if (evt.type == EventType.warDeclared) report.warsDeclared++;
      if (evt.type == EventType.provinceOccupied) report.provincesTaken++;
      if (evt.type == EventType.battleFought) report.battlesFought++;
      if (evt.type == EventType.treatyBroken) report.treatiesBroken++;
      if (evt.type == EventType.nationDefeated) report.nationsDefeated++;
    }
    return report;
  }
}
