// M42 from the C# suite: the four factions have moods and weight that decisions
// move and a save keeps, and the hybrid war has a third arm that costs money and
// can be traced back. Ported case for case from M42_FactionsAndHybridWarTests.cs,
// except ProfilingHasASlotForFactions: the Dart port carries no profiler (the C#
// profiling slots are deliberately not ported).
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/cyber_system.dart';
import 'package:imperium/src/sim/diplomacy/espionage_system.dart';
import 'package:imperium/src/sim/politics/faction_system.dart';
import 'package:imperium/src/sim/save_codec.dart';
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

  Simulation newSimulation([int seed = 420]) =>
      Simulation.createNew(map, seed, SimulationConfig(), 1);

  test('AWarPleasesTheOfficersAndAngersTheWorkers', () {
    final Simulation simulation = newSimulation();
    final NationState nation = simulation.world.nations[simulation.world.playerNation];
    final int armyBefore = nation.factionMood[Faction.army];
    final int workersBefore = nation.factionMood[Faction.workers];

    FactionSystem.onWarDeclared(nation);
    expect(nation.factionMood[Faction.army], greaterThan(armyBefore));
    expect(nation.factionMood[Faction.workers], lessThan(workersBefore));

    final int taxBefore = nation.factionMood[Faction.workers];
    FactionSystem.onTaxSet(nation, 70);
    expect(nation.factionMood[Faction.workers], lessThan(taxBefore));
  });

  test('InfluenceComesFromTheCountryAndAMoodSurvivesASave', () {
    final Simulation simulation = newSimulation();
    final NationState nation = simulation.world.nations[simulation.world.playerNation];
    FactionSystem.recompute(simulation, nation);
    for (int f = 0; f < FactionSystem.count; f++) {
      expect(nation.factionInfluence[f], inInclusiveRange(5, 95));
    }
    // a country with soldiers has an army faction with weight, not a placeholder
    expect(nation.factionInfluence[Faction.army], greaterThan(5));

    nation.factionMood[Faction.clergy] = 12;
    nation.factionInfluence[Faction.clergy] = 70;
    final WorldState loaded = SaveCodec.readWorld(simulation.save(), simulation.map);
    final NationState again = loaded.nations[nation.id];
    expect(again.factionMood[Faction.clergy], 12);
    expect(again.factionInfluence[Faction.clergy], 70);
  });

  test('AnAngryStrongFactionTurnsAndShakesTheCountry', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final NationState nation = world.nations[world.playerNation];
    nation.factionMood[Faction.workers] = 5;
    nation.factionInfluence[Faction.workers] = 90;
    final int stabilityBefore = nation.stability;
    final int months = simulation.config.economyTicks;
    simulation.advanceTo(world.tick + months, false);
    expect(nation.stability, lessThan(stabilityBefore));
    // acting lets some of the anger out, so it is not a permanent spiral
    expect(nation.factionMood[Faction.workers], greaterThan(5));
  });

  test('SpyOrderFromNationPickerResolvesToAForeignControlledProvince', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final NationState actor = world.nations[world.playerNation];
    NationState? target;
    for (final NationState? n in world.nations) {
      if (n != null && n.id != 0 && n.id != actor.id && n.capitalProvince >= 0) {
        target = n;
        break;
      }
    }
    expect(target, isNotNull);
    actor.treasury = 100;
    final CommandResult result = simulation.apply(SimCommand(CommandType.runSpyMission, actor.id, world.tick,
        targetNation: target!.id, textId: SpyMission.incite));
    expect(result.outcome, CommandOutcome.accepted);
    expect(actor.treasury, 100 - EspionageSystem.missionCost);
    final SimEvent evt = world.events[world.events.count - 1];
    expect(evt.target, target.id);
    expect(evt.provinceId, target.capitalProvince);
    expect(evt.value, SpyMission.incite);
  });

  test('ACyberOperationCostsMoneyAndEitherHurtsTheTargetOrIsTracedBack', () {
    final Simulation simulation = newSimulation();
    final WorldState world = simulation.world;
    final NationState actor = world.nations[world.playerNation];
    NationState? target;
    for (int n = 1; n < world.nations.length; n++) {
      if (n != actor.id && world.nations[n] != null) {
        target = world.nations[n];
        break;
      }
    }
    expect(target, isNotNull);
    actor.treasury = 500;
    final int before = actor.treasury;
    target!.treasury = 200;

    simulation.apply(SimCommand(CommandType.cyberAttack, actor.id, world.tick,
        targetNation: target.id, textId: CyberTarget.stability));
    expect(actor.treasury, before - CyberSystem.cost);
    // one of the two outcomes has to have happened, and the event log says which
    bool logged = false;
    for (int i = 0; i < world.events.count; i++) {
      if (world.events[i].type == EventType.cyberAttack) logged = true;
    }
    expect(logged, isTrue);
  });
}
