// M45 from the C# suite: a border line takes two units, one per tile, remembers
// where each was sent across a save, and the campaign timeline pages without
// leaking a private decision or dropping an event. Ported case for case from
// M45_FrontAndTimelineTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/front_system.dart';
import 'package:imperium/src/sim/military/movement_system.dart';
import 'package:imperium/src/sim/narrative/campaign_timeline.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation([int seed = 450]) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('BorderPlannerDistributesTwoUnitsAndRestoresItsAssignmentsFromSave', () {
    final Simulation sim = newSimulation();
    int a = -1, b = -1;
    int actor = 0;
    for (final ProvinceState p in sim.world.provinces) {
      if (p.controller == 0 || !FrontSystem.isBorder(sim, p.controller, p.id)) continue;
      for (final int n in sim.map.neighbors(p.id)) {
        if (FrontSystem.isBorder(sim, p.controller, n)) {
          a = p.id;
          b = n;
          actor = p.controller;
          break;
        }
      }
      if (a >= 0) break;
    }
    expect(a >= 0 && b >= 0, isTrue);
    sim.world.playerNation = actor;
    sim.world.armies.clear();
    final NationState nation = sim.world.nations[actor];
    nation.armyIds.clear();
    for (int i = 1; i <= 2; i++) {
      sim.world.armies.add(Army()
        ..id = i
        ..nation = actor
        ..provinceId = a
        ..moveTarget = -1
        ..strength = 20
        ..fuel = Army.fuelCapacity);
      nation.armyIds.add(i);
    }
    expect(sim.apply(SimCommand(CommandType.activateFront, actor, 0)).outcome,
        isNot(CommandOutcome.accepted));
    expect(sim.apply(SimCommand(CommandType.addFrontTile, actor, 0, provinceId: a)).outcome,
        CommandOutcome.accepted);
    expect(sim.apply(SimCommand(CommandType.addFrontTile, actor, 0, provinceId: a)).outcome,
        isNot(CommandOutcome.accepted));
    expect(sim.apply(SimCommand(CommandType.addFrontTile, actor, 0, provinceId: b)).outcome,
        CommandOutcome.accepted);
    expect(sim.apply(SimCommand(CommandType.activateFront, actor, 0)).outcome,
        CommandOutcome.accepted);
    expect(sim.world.armies[1].moveTarget, b);
    final Simulation loaded = Simulation.load(sim.save(), sim.map, sim.config);
    final NationState again = loaded.world.nations[actor];
    expect(again.frontActive, isTrue);
    expect(again.frontTiles, <int>[a, b]);
    expect(loaded.world.armies[1].frontTile, b);
    for (int i = 0; i < 500 && loaded.world.armies[1].isMoving; i++) {
      MovementSystem.tick(loaded);
    }
    expect(FrontSystem.covered(loaded.world, again), 2);
  });

  test('TimelinePaginatesWithoutLeakingPrivateDecisionsOrDroppingEvents', () {
    final Simulation sim = newSimulation();
    final int player = sim.world.playerNation;
    for (int i = 1; i <= 6; i++) {
      sim.world.events.append(SimEvent.simple(i, EventType.warDeclared, player));
    }
    sim.world.events.append(SimEvent(7, EventType.campaignDecision, player, 0, -1, -1,
        CommandType.setTaxRate, -1, Visibility.forNation(player)));
    sim.world.events.append(SimEvent.simple(8, EventType.tradePactSigned, player));
    final Simulation loaded = Simulation.load(sim.save(), sim.map, sim.config);
    final (List<SimEvent> first, int next) =
        CampaignTimeline.page(loaded.world, player, 1, -1);
    final (List<SimEvent> last, int end) =
        CampaignTimeline.page(loaded.world, player, 1, next);
    expect(first.map((SimEvent e) => e.tick).toList(), <int>[6, 5, 4, 3]);
    expect(last.map((SimEvent e) => e.tick).toList(), <int>[2, 1]);
    expect(end, -1);
    expect(CampaignTimeline.page(loaded.world, player, 2, -1).$1.length, 1);
    expect(CampaignTimeline.page(loaded.world, player, 3, -1).$1.length, 1);
    expect(CampaignTimeline.page(loaded.world, 0, 3, -1).$1, isEmpty);
  });
}
