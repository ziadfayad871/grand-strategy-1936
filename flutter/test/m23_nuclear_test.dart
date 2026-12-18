// M23 from the C# suite: a nuclear programme needs industry behind it, every step
// costs money, the warhead is spent by one strike, and the strike leaves a province
// changed and the world angry. Ported case for case from M23_NuclearTests.cs.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/economy/buildings.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';
import 'package:imperium/src/sim/world/nuclear.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('1936');
  });

  /// A rich player and the first nation that is not it, as the C# fixture builds it.
  (Simulation, NationState, NationState) armed(int seed) {
    final Simulation simulation = Simulation.createNew(map, seed, SimulationConfig(), 1);
    final WorldState world = simulation.world;
    final NationState player = world.nations[world.playerNation];
    NationState? enemy;
    for (int i = 1; i < world.nations.length && enemy == null; i++) {
      if (i != player.id && !world.nations[i].isDefeated) enemy = world.nations[i];
    }
    expect(enemy, isNotNull);
    player.treasury = 5000;
    return (simulation, player, enemy!);
  }

  void giveFactories(Simulation simulation, NationState player, int count) {
    int given = 0;
    for (final ProvinceState province in simulation.world.provinces) {
      if (given >= count) break;
      if (province.controller != player.id) continue;
      province.building = BuildingKind.civilianFactory;
      province.buildProgress = 100;
      given++;
    }
    expect(given, count, reason: 'the player needs $count provinces to place factories in');
  }

  test('WithoutFactoriesTheProgrammeCannotStart', () {
    final (Simulation simulation, NationState player, NationState _) = armed(81);
    final CommandResult result = simulation.apply(
        SimCommand(CommandType.fundNuclearProgramme, player.id, simulation.world.tick));

    expect(result.outcome, CommandOutcome.rejectedNotAllowed);
    expect(player.nuclearProgress, 0);
    expect(player.treasury, 5000);
  });

  test('EachStepCostsMoneyAndTheLastStepMakesAWarhead', () {
    final (Simulation simulation, NationState player, NationState _) = armed(82);
    giveFactories(simulation, player, Nuclear.requiredFactories);

    int steps = 0;
    while (!player.hasWarhead && steps < 40) {
      final CommandResult step = simulation.apply(
          SimCommand(CommandType.fundNuclearProgramme, player.id, simulation.world.tick));
      expect(step.outcome, CommandOutcome.accepted);
      steps++;
    }

    expect(player.hasWarhead, isTrue, reason: 'enough funded steps make a warhead');
    expect(player.treasury, 5000 - steps * Nuclear.fundCost);
    expect(player.nuclearProgress, Nuclear.readyAt);
  });

  test('TheProgrammeStopsWhenTheTreasuryRunsOut', () {
    final (Simulation simulation, NationState player, NationState _) = armed(83);
    giveFactories(simulation, player, Nuclear.requiredFactories);
    player.treasury = Nuclear.fundCost - 1;

    final CommandResult result = simulation.apply(
        SimCommand(CommandType.fundNuclearProgramme, player.id, simulation.world.tick));

    expect(result.outcome, CommandOutcome.rejectedInsufficientFunds);
    expect(player.nuclearProgress, 0);
  });

  test('AStrikeNeedsAWarAndAWarhead', () {
    final (Simulation simulation, NationState player, NationState enemy) = armed(84);
    int target = -1;
    for (int i = 0; i < simulation.world.provinces.length && target < 0; i++) {
      if (simulation.world.provinces[i].controller == enemy.id) target = i;
    }
    expect(target, greaterThanOrEqualTo(0));

    final CommandResult noWarhead = simulation
        .apply(SimCommand(CommandType.nuclearStrike, player.id, simulation.world.tick, provinceId: target));
    expect(noWarhead.outcome, CommandOutcome.rejectedNotAllowed);

    player.hasWarhead = true;
    final CommandResult noWar = simulation
        .apply(SimCommand(CommandType.nuclearStrike, player.id, simulation.world.tick, provinceId: target));
    expect(noWar.outcome, CommandOutcome.rejectedNotAtWar);
    expect(player.hasWarhead, isTrue, reason: 'a refused strike does not spend the warhead');
  });

  test('TheStrikeChangesTheProvinceAndTheWorldRemembersIt', () {
    final (Simulation simulation, NationState player, NationState enemy) = armed(85);
    final WorldState world = simulation.world;
    int target = -1;
    for (int i = 0; i < world.provinces.length && target < 0; i++) {
      if (world.provinces[i].controller == enemy.id) target = i;
    }
    final ProvinceState province = world.provinces[target];
    province.building = BuildingKind.farm;
    province.buildProgress = 100;
    province.fortification = 4;
    province.population = 1000;
    province.unrest = 10;
    player.hasWarhead = true;
    simulation.apply(SimCommand(CommandType.declareWar, player.id, world.tick, targetNation: enemy.id));
    final int stability = enemy.stability;

    final CommandResult result = simulation
        .apply(SimCommand(CommandType.nuclearStrike, player.id, world.tick, provinceId: target));

    expect(result.outcome, CommandOutcome.accepted);
    expect(province.building, 0);
    expect(province.fortification, 0);
    expect(province.population, 500);
    expect(province.unrest, 60);
    expect(player.hasWarhead, isFalse, reason: 'the warhead is spent');
    expect(enemy.grievances[player.id], 255);
    expect(enemy.stability, lessThan(stability));
    expect(world.events.ofType(EventType.nuclearStrike), isNotEmpty, reason: 'the strike is in the log');
  });

  test('TheProgrammeSurvivesASave', () {
    final (Simulation simulation, NationState player, NationState _) = armed(86);
    giveFactories(simulation, player, Nuclear.requiredFactories);
    player.nuclearProgress = 64;

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), map);

    expect(loaded.nations[player.id].nuclearProgress, 64);
  });
}
