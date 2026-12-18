// Port of src/GrandStrategy.Sim/Simulation/GoalSystem.cs.
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';

class GoalSystem {
  static void monthly(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated || nation.goalAchieved) continue;
      if (nation.goal.kind == GoalKind.none) continue;

      bool achieved = false;
      switch (nation.goal.kind) {
        case GoalKind.surviveYears:
          achieved = world.tick >= nation.goal.deadlineTick;
          break;
        case GoalKind.captureProvinces:
          achieved = world.countControlledBy(nation.id) >= nation.goal.target;
          break;
        case GoalKind.reachTreasury:
          achieved = nation.treasury >= nation.goal.target;
          break;
        case GoalKind.breakCoalition:
          achieved = nation.warsDeclared == 0 && world.tick >= nation.goal.deadlineTick;
          break;
      }
      if (!achieved) continue;
      nation.goalAchieved = true;
      world.events.append(SimEvent(world.tick, EventType.goalAchieved, nation.id, 0, -1, -1,
          nation.goal.kind, -1, Visibility.publicAll));
    }
  }
}
