// Port of src/GrandStrategy.Sim/Military/SupplySystem.cs.
import '../commands.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/base_system.dart';
import '../science/research.dart';
import 'air_force.dart';
import 'navy.dart';

class SupplySystem {
  static final List<double> phaseMs = List<double>.filled(5, 0);
  static int phaseCalls = 0;

  static void recalculate(Simulation simulation) {
    final WorldState world = simulation.world;
    final int count = world.provinces.length;
    if (world.supplyDistance.length != count) world.supplyDistance = List<int>.filled(count, -1);
    for (int i = 0; i < count; i++) {
      world.supplyDistance[i] = -1;
    }

    final config = simulation.config;
    final List<int> queue = List<int>.filled(count, 0);
    for (int nationId = 1; nationId < world.nations.length; nationId++) {
      final NationState nation = world.nations[nationId];
      if (nation.isDefeated) continue;
      int head = 0, tail = 0;
      bool hasSource = false;
      final int capital = nation.capitalProvince;
      if (capital >= 0 && world.provinces[capital].controller == nationId) {
        queue[tail++] = capital;
        world.supplyDistance[capital] = 0;
        hasSource = true;
      }

      for (int b = 0; b < world.bases.length; b++) {
        final MilitaryBase held = world.bases[b];
        if (held.owner != nationId) continue;
        final int baseProvince = held.provinceId;
        if (baseProvince < 0 || baseProvince >= count) continue;
        if (world.supplyDistance[baseProvince] >= 0) continue;
        final int controller = world.provinces[baseProvince].controller;
        if (controller != nationId && controller != held.host) continue;
        world.supplyDistance[baseProvince] = 0;
        queue[tail++] = baseProvince;
        hasSource = true;
        if (held.kind == BaseKind.naval) {
          final List<int> reach = BaseSystem.navalReach(simulation, baseProvince, nationId);
          for (int r = 0; r < reach.length; r++) {
            final int lane = reach[r];
            if (world.supplyDistance[lane] >= 0) continue;
            world.supplyDistance[lane] = BaseSystem.navalSeedDistance;
            queue[tail++] = lane;
          }
        }
      }

      if (!hasSource) continue;
      final int maxHops = config.maxSupplyHops + ResearchSystem.extraSupplyHops(world, nationId);
      while (head < tail) {
        final int current = queue[head++];
        final int distance = world.supplyDistance[current];
        if (distance >= maxHops) continue;

        final int neighbourCount = simulation.map.neighborCount(current);
        for (int i = 0; i < neighbourCount; i++) {
          final int next = simulation.map.neighborAt(current, i);
          if (world.provinces[next].controller != nationId) continue;
          if (world.supplyDistance[next] >= 0) continue;
          world.supplyDistance[next] = distance + 1;
          queue[tail++] = next;
        }

        final int links = simulation.sea.count(current);
        for (int i = 0; i < links; i++) {
          final int next = simulation.sea.at(current, i);
          if (world.provinces[next].controller != nationId) continue;
          if (world.supplyDistance[next] >= 0) continue;
          world.supplyDistance[next] = distance + 3;
          queue[tail++] = next;
        }
      }
    }

    final List<int> interdiction = List<int>.filled(count, 0);
    final List<int> marks = List<int>.filled(count, 0);
    final List<int> depth = List<int>.filled(count, 0);
    int generation = 0;
    for (int w = 0; w < world.airWings.length; w++) {
      final AirWing wing = world.airWings[w];
      if (wing.planes <= 0 || wing.mission != AirMission.interdiction) continue;
      int head = 0, tail = 0;
      generation++;
      queue[tail++] = wing.provinceId;
      marks[wing.provinceId] = generation;
      depth[wing.provinceId] = 0;
      while (head < tail) {
        final int current = queue[head++];
        final int d = depth[current];
        if (d >= AirSystem.reachHops) continue;
        final int aroundCount = simulation.map.neighborCount(current);
        for (int n = 0; n < aroundCount; n++) {
          final int next = simulation.map.neighborAt(current, n);
          if (marks[next] == generation) continue;
          marks[next] = generation;
          depth[next] = d + 1;
          queue[tail++] = next;
        }
      }
      for (int q = 0; q < tail; q++) {
        final int m = queue[q];
        final int controller = world.provinces[m].controller;
        if (controller == 0 || controller == wing.nation) continue;
        final NationState? owner = world.nation(controller);
        if (owner == null || !owner.isAtWarWith(wing.nation)) continue;
        interdiction[m] = AirSystem.interdictionSupplyCut;
      }
    }

    final List<double> blockade = List<double>.filled(world.nations.length, 0);
    final List<int> blockaders = List<int>.filled(world.nations.length, 0);
    final List<int> escorts = List<int>.filled(world.nations.length, 0);
    for (int f = 0; f < world.fleets.length; f++) {
      final Fleet fleet = world.fleets[f];
      if (fleet.ships <= 0) continue;
      if (fleet.mission == FleetMission.escort) {
        escorts[fleet.nation]++;
        continue;
      }
      if (fleet.mission != FleetMission.blockade) continue;
      if (fleet.provinceId < 0 || fleet.provinceId >= count) continue;
      final int held = world.provinces[fleet.provinceId].controller;
      if (held == 0 || held == fleet.nation) continue;
      final NationState? coast = world.nation(held);
      if (coast == null || !coast.isAtWarWith(fleet.nation)) continue;
      blockaders[held]++;
    }
    for (int n = 1; n < world.nations.length; n++) {
      if (blockaders[n] == 0) {
        blockade[n] = 1.0;
        continue;
      }
      int percent = blockaders[n] * NavySystem.blockadePercentPerFleet - escorts[n] * NavySystem.escortReliefPercent;
      if (percent < 0) percent = 0;
      if (percent > NavySystem.maxBlockadePercent) percent = NavySystem.maxBlockadePercent;
      blockade[n] = 1.0 - percent / 100.0;
    }
    for (int i = 0; i < count; i++) {
      int distance = world.supplyDistance[i];
      if (distance >= 0 && world.provinces[i].controller != 0) distance += interdiction[i] ~/ 10;
      int level;
      if (distance < 0) {
        level = 0;
      } else {
        final int computed = 100 - distance * config.supplyLossPerHop;
        level = computed < 10 ? 10 : (computed > 100 ? 100 : computed);
      }
      final ProvinceState province = world.provinces[i];
      final int heldBy = province.controller;
      if (heldBy != 0 && blockade[heldBy] < 1.0 && level > 10) {
        final int starved = (level * blockade[heldBy]).toInt();
        level = starved < 10 ? 10 : starved;
      }
      final bool wasCut = province.supplyLevel == 0 && province.controller != 0;
      province.supplyLevel = level;
      if (wasCut && level > 0) {
        world.events.append(SimEvent(world.tick, EventType.supplyRestored, province.controller, 0, i, -1, level, -1,
            Visibility.publicAll));
      } else if (!wasCut && level == 0 && province.controller != 0 && province.owner == province.controller) {
        world.events.append(SimEvent(world.tick, EventType.supplyCut, province.controller, 0, i, -1, 0, -1,
            Visibility.publicAll));
      }
    }

    for (int i = 0; i < world.armies.length; i++) {
      final Army army = world.armies[i];
      final ProvinceState province = world.provinces[army.provinceId];
      army.supply = province.supplyLevel;
    }
    phaseCalls++;
  }

  static bool isCutOff(WorldState world, int provinceId) =>
      world.supplyDistance.length > provinceId && world.supplyDistance[provinceId] < 0;
}
