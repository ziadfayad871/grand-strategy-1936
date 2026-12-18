// M39 from the C# suite: research is a project with a cost, a prerequisite and an
// effect read from the completed list. Points arrive monthly from industry and
// ground, machines keep their own laboratories running, and the finished work is
// carried by the save. Ported case for case from M39_ResearchTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/military/combat_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/science/research.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  Simulation newSimulation(int seed) => Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('AProjectCostsPointsAndCompletesWhenPaid', () {
    final Simulation simulation = newSimulation(901);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    expect(player.researchTech, 0);

    final CommandResult started = simulation.apply(SimCommand(CommandType.startResearch, player.id,
        world.tick, amount: Techs.infantryWeapons));
    expect(started.outcome, CommandOutcome.accepted);
    expect(player.researchTech, Techs.infantryWeapons);

    final int points = ResearchSystem.pointsPerMonth(world, player.id);
    expect(points, greaterThan(0));

    ResearchSystem.monthly(simulation);
    expect(player.researchProgress, points);
    expect(ResearchSystem.has(player, Techs.infantryWeapons), isFalse);

    for (int month = 0;
        month < 60 && !ResearchSystem.has(player, Techs.infantryWeapons);
        month++) {
      ResearchSystem.monthly(simulation);
    }

    expect(ResearchSystem.has(player, Techs.infantryWeapons), isTrue,
        reason: 'sixty months of points has to finish a 60-point technology');
    expect(player.researchTech, 0);
  });

  test('APrerequisiteIsEnforced', () {
    final Simulation simulation = newSimulation(902);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];

    final CommandResult tooEarly = simulation.apply(
        SimCommand(CommandType.startResearch, player.id, world.tick, amount: Techs.armour));
    expect(tooEarly.outcome, isNot(CommandOutcome.accepted));

    player.techs.add(Techs.infantryWeapons);
    player.techs.add(Techs.artilleryDoctrine);
    final CommandResult now = simulation.apply(
        SimCommand(CommandType.startResearch, player.id, world.tick, amount: Techs.armour));
    expect(now.outcome, CommandOutcome.accepted);
  });

  test('AFinishedTechnologyChangesTheNumbersItNames', () {
    final Simulation simulation = newSimulation(903);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    int provinceId = -1;
    for (int i = 0; i < world.provinces.length; i++) {
      if (world.provinces[i].controller == player.id) {
        provinceId = i;
        break;
      }
    }
    final Army army = Army()
      ..id = 700
      ..nation = player.id
      ..provinceId = provinceId
      ..strength = 100
      ..morale = 80
      ..supply = 80;
    final double before =
        CombatSystem.estimatePower(simulation, army, world.provinces[provinceId], true);

    player.techs.add(Techs.infantryWeapons);
    player.techs.add(Techs.artilleryDoctrine);
    final double after =
        CombatSystem.estimatePower(simulation, army, world.provinces[provinceId], true);

    expect(after, greaterThan(before),
        reason: 'two army technologies have to show up in the power estimate');
    expect(ResearchSystem.armyMultiplier(world, player.id), closeTo(1.14, 0.001));
    expect(ResearchSystem.incomeMultiplier(world, player.id), closeTo(1.0, 0.001));

    player.techs.add(Techs.assemblyLine);
    expect(ResearchSystem.incomeMultiplier(world, player.id), closeTo(1.08, 0.001));
    player.techs.add(Techs.logistics);
    expect(ResearchSystem.extraSupplyHops(world, player.id), 1);
  });

  test('TheMachinesPickTheirOwnProjects', () {
    final Simulation simulation = newSimulation(904);
    final WorldState world = simulation.world;
    int running = 0;
    for (int i = 1; i < world.nations.length; i++) {
      if (i != world.playerNation && world.nations[i].researchTech != 0) running++;
    }
    expect(running, 0);

    ResearchSystem.monthly(simulation);

    int started = 0, machines = 0;
    for (int i = 1; i < world.nations.length; i++) {
      if (i == world.playerNation || world.nations[i].isDefeated) continue;
      machines++;
      if (world.nations[i].researchTech != 0) started++;
    }
    expect(machines, greaterThan(50),
        reason: 'the fixture world needs a real field of nations, found $machines');
    expect(started, machines);
  });

  test('ResearchSurvivesASaveAndReload', () {
    final Simulation simulation = newSimulation(905);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    player.techs.add(Techs.assemblyLine);
    simulation.apply(SimCommand(CommandType.startResearch, player.id, world.tick,
        amount: Techs.logistics));
    ResearchSystem.monthly(simulation);
    final int progress = player.researchProgress;

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    final NationState reloaded = loaded.nations[player.id];

    expect(ResearchSystem.has(reloaded, Techs.assemblyLine), isTrue);
    expect(reloaded.researchTech, Techs.logistics);
    expect(reloaded.researchProgress, progress);
  });
}
