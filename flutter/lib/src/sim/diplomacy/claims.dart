// Port of src/GrandStrategy.Sim/Diplomacy/Claims.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class Claims {
  static const int none = 255;
  static const int grievance = 12;
  static const int occupationUnrest = 8;

  static bool isClaimedBy(ProvinceState province, int nation) {
    return province.claimedBy == nation;
  }

  static bool borders(Simulation simulation, int nation, int provinceId) {
    final List<int> neighbours = simulation.map.neighbors(provinceId);
    for (int i = 0; i < neighbours.length; i++) {
      if (simulation.world.provinces[neighbours[i]].controller == nation) return true;
    }
    return false;
  }

  static (bool, String) canClaim(
      Simulation simulation, NationState actor, ProvinceState province) {
    if (province.controller == actor.id) return (false, 'المحافظة في إيدك أصلاً');
    if (province.claimedBy == actor.id) return (false, 'إنت طالبها بالفعل');
    if (province.owner == actor.id) return (false, 'المحافظة ملكك، محتاجة تحرير مش مطالبة');
    if (!borders(simulation, actor.id, province.id)) {
      return (false, 'المحافظة مش على حدودك، المطالبة لازم تكون على أرض جيرانك');
    }
    return (true, '');
  }

  static CommandResult declare(Simulation simulation, SimCommand command, NationState actor) {
    final WorldState world = simulation.world;
    final int provinceId = command.provinceId;
    if (provinceId < 0 || provinceId >= world.provinces.length) {
      return CommandResult(CommandOutcome.rejectedInvalidTarget, command);
    }
    final ProvinceState province = world.provinces[provinceId];
    final (bool ok, String _) = canClaim(simulation, actor, province);
    if (!ok) return CommandResult(CommandOutcome.rejectedNotAllowed, command);

    province.claimedBy = actor.id;
    province.claimedSince = world.tick;
    final NationState? holder = world.nation(province.owner);
    if (holder != null && holder.id != actor.id) {
      holder.grievances[actor.id] = math.min(255, holder.grievances[actor.id] + grievance);
    }
    world.events.append(SimEvent(world.tick, EventType.provinceClaimed, actor.id, province.owner,
        provinceId, -1, 0, -1, Visibility.publicAll));
    return CommandResult(CommandOutcome.accepted, command);
  }

  static int occupationUnrestFor(ProvinceState province, int occupier) {
    return province.claimedBy == occupier ? occupationUnrest : 20;
  }
}
