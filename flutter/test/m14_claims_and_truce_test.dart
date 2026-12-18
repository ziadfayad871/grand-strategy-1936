// M14 from the C# suite: a claim and a ceasefire are the two ways out of a war
// that the player could not reach before - one makes a province cheaper to take,
// the other stops the fighting without settling who won. Ported case for case from
// M14_ClaimsAndTruceTests.cs, on the modern map the C# cases use.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/province_definition.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/diplomacy/claims.dart';
import 'package:imperium/src/sim/diplomacy/peace_terms.dart';
import 'package:imperium/src/sim/diplomacy/war_score.dart';
import 'package:imperium/src/sim/military/combat_system.dart';
import 'package:imperium/src/sim/military/occupation_resistance.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  int tag(String code) {
    for (final NationDefinition nation in map.nations.cast<NationDefinition>()) {
      if (nation.tag.toUpperCase() == code.toUpperCase()) return nation.id;
    }
    throw StateError('no nation $code');
  }

  Simulation start() {
    final Simulation simulation = Simulation.createNew(map, 2026, SimulationConfig(), tag('EGY'));
    simulation.world.paused = false;
    return simulation;
  }

  /// A province held by someone else that touches ground the player holds.
  (int, int) neighbourProvince(Simulation simulation) {
    final WorldState world = simulation.world;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != world.playerNation) continue;
      for (final int next in simulation.map.neighbors(p)) {
        final ProvinceState other = world.provinces[next];
        if (other.controller == world.playerNation || other.controller == 0) continue;
        if (other.owner != other.controller) continue;
        return (next, other.controller);
      }
    }
    return (-1, 0);
  }

  /// Builds the war score up until [term] is a demand the other side must answer.
  void gainSettlementScore(Simulation simulation, NationState player, NationState enemy, int term,
      {int province = -1}) {
    final WorldState world = simulation.world;
    final War war = world.findWar(player.id, enemy.id)!;
    final int demand = WarScore.demand(simulation, war, term, province);
    for (final ProvinceState ground in world.provinces) {
      if (WarScore.ofAttacker(simulation, war) >= demand) break;
      if (ground.owner == enemy.id && ground.controller == enemy.id && !ground.isCapital) {
        CombatSystem.occupy(simulation, ground, player.id, enemy.id);
      }
    }
    expect(WarScore.ofAttacker(simulation, war), greaterThanOrEqualTo(demand));
  }

  test('AClaimNeedsGroundNextToItAndIsRememberedByTheHolder', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final (int target, int holder) = neighbourProvince(simulation);
    expect(target, greaterThanOrEqualTo(0));

    final int before = world.nations[holder].grievances[world.playerNation];
    final CommandResult result = simulation
        .apply(SimCommand(CommandType.claimProvince, world.playerNation, world.tick, provinceId: target));

    expect(result.accepted, isTrue);
    expect(world.provinces[target].claimedBy, world.playerNation);
    expect(world.provinces[target].claimedSince, world.tick);
    expect(world.nations[holder].grievances[world.playerNation], greaterThan(before));

    // a province that does not touch the player is a wish, not a claim
    int far = -1;
    for (int p = 0; p < world.provinces.length && far < 0; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller == 0 || province.controller == world.playerNation) continue;
      if (province.owner != province.controller) continue;
      if (Claims.borders(simulation, world.playerNation, p)) continue;
      far = p;
    }
    expect(far, greaterThanOrEqualTo(0));
    final CommandResult refused = simulation
        .apply(SimCommand(CommandType.claimProvince, world.playerNation, world.tick, provinceId: far));
    expect(refused.accepted, isFalse);
    expect(world.provinces[far].claimedBy, isNot(world.playerNation));
  });

  test('TakingAClaimedProvinceAngersItsPeopleLessThanTakingAStranger', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final (int claimed, int holder) = neighbourProvince(simulation);
    expect(claimed, greaterThanOrEqualTo(0));
    simulation
        .apply(SimCommand(CommandType.claimProvince, world.playerNation, world.tick, provinceId: claimed));

    int plain = -1;
    for (int p = 0; p < world.provinces.length && plain < 0; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != holder || province.owner != holder) continue;
      if (p == claimed) continue;
      plain = p;
    }
    expect(plain, greaterThanOrEqualTo(0));

    final int claimedBefore = world.provinces[claimed].unrest;
    final int plainBefore = world.provinces[plain].unrest;
    CombatSystem.occupy(simulation, world.provinces[claimed], world.playerNation, holder);
    CombatSystem.occupy(simulation, world.provinces[plain], world.playerNation, holder);

    final int claimedGain = world.provinces[claimed].unrest - claimedBefore;
    final int plainGain = world.provinces[plain].unrest - plainBefore;
    expect(claimedGain, Claims.occupationUnrest);
    expect(plainGain, greaterThan(claimedGain));
  });

  test('ACeasefireIsCheaperThanPeaceForANationThatIsNotBeaten', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int enemy = tag('LBY');
    simulation.apply(SimCommand(CommandType.declareWar, world.playerNation, world.tick, targetNation: enemy));

    // a nation that has spent something on the war but is not losing will take a pause
    world.nations[enemy].warExhaustion = 35;
    expect(
        PeaceTerms.wouldAccept(simulation, world.nations[enemy], world.nations[world.playerNation],
            PeaceTerm.white, 0, -1),
        isFalse);
    expect(
        PeaceTerms.wouldAccept(simulation, world.nations[enemy], world.nations[world.playerNation],
            PeaceTerm.truce, 0, -1),
        isTrue);
  });

  test('ACeasefireStopsTheWarAndHoldsUntilItLapses', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int enemy = tag('LBY');
    simulation.apply(SimCommand(CommandType.declareWar, world.playerNation, world.tick, targetNation: enemy));
    expect(world.nations[world.playerNation].isAtWarWith(enemy), isTrue);

    world.nations[enemy].warExhaustion = 35;
    final CommandResult truce = simulation.apply(SimCommand(CommandType.offerPeace, world.playerNation,
        world.tick, targetNation: enemy, amount: PeaceTerm.truce));
    expect(truce.accepted, isTrue);
    expect(world.nations[world.playerNation].isAtWarWith(enemy), isFalse);
    expect(world.nations[enemy].isAtWarWith(world.playerNation), isFalse);

    final Treaty? signed = world.findTreaty(TreatyKind.truce, world.playerNation, enemy);
    expect(signed, isNotNull);
    expect(signed!.expiryTick, greaterThan(world.tick));

    // nobody restarts the war while the ceasefire stands
    final CommandResult again = simulation
        .apply(SimCommand(CommandType.declareWar, world.playerNation, world.tick, targetNation: enemy));
    expect(again.accepted, isFalse);

    // once it lapses the war is off the table again
    simulation.world.paused = false;
    simulation.advanceTo(world.tick + GameTime.ticksPerDay, false);
    signed.expiryTick = world.tick - 1;
    expect(signed.isActive(world.tick), isFalse);
    final CommandResult after = simulation
        .apply(SimCommand(CommandType.declareWar, world.playerNation, world.tick, targetNation: enemy));
    expect(after.accepted, isTrue);
  });

  test('AWarIsDeclaredWithAGoalAndTheScoreCountsTheGroundTaken', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int enemy = tag('LBY');
    simulation.apply(SimCommand(CommandType.declareWar, world.playerNation, world.tick,
        targetNation: enemy, textId: WarGoal.conquest));

    final War? war = world.findWar(world.playerNation, enemy);
    expect(war, isNotNull);
    expect(war!.goal, WarGoal.conquest);
    expect(war.isRunning, isTrue);
    expect(WarScore.ofAttacker(simulation, war), 0);

    int taken = -1;
    for (int p = 0; p < world.provinces.length && taken < 0; p++) {
      if (world.provinces[p].owner == enemy && world.provinces[p].controller == enemy) taken = p;
    }
    expect(taken, greaterThanOrEqualTo(0));
    CombatSystem.occupy(simulation, world.provinces[taken], world.playerNation, enemy);

    expect(WarScore.held(simulation, war), 1);
    expect(WarScore.ofAttacker(simulation, war), greaterThan(0));
    expect(WarScore.explainArabic(simulation, war, world.playerNation), contains('محافظة'));
    // a war in its first month says so in words: "0 months" reads as a broken counter
    expect(WarScore.explainArabic(simulation, war, world.playerNation), contains('بدأت الشهر ده'));
  });

  test('GroundIsGivenUpOnlyWhenTheScoreIsThere', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int enemy = tag('LBY');
    simulation.apply(SimCommand(CommandType.declareWar, world.playerNation, world.tick, targetNation: enemy));

    int mine = -1;
    for (int p = 0; p < world.provinces.length && mine < 0; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.owner == world.playerNation &&
          province.controller == world.playerNation &&
          !province.isCapital) {
        mine = p;
      }
    }
    expect(mine, greaterThanOrEqualTo(0));

    final CommandResult early = simulation.apply(SimCommand(CommandType.offerPeace, world.playerNation,
        world.tick, targetNation: enemy, provinceId: mine, amount: PeaceTerm.cedeProvince));
    expect(early.accepted, isFalse);

    // take their ground until the score says the war is won, then the same offer is signed
    final War war = world.findWar(world.playerNation, enemy)!;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].owner != enemy || world.provinces[p].controller != enemy) continue;
      if (WarScore.ofAttacker(simulation, war) >= 60) break;
      CombatSystem.occupy(simulation, world.provinces[p], world.playerNation, enemy);
    }
    expect(WarScore.ofAttacker(simulation, war),
        greaterThanOrEqualTo(WarScore.demand(simulation, war, PeaceTerm.cedeProvince, mine)));

    final CommandResult late = simulation.apply(SimCommand(CommandType.offerPeace, world.playerNation,
        world.tick, targetNation: enemy, provinceId: mine, amount: PeaceTerm.cedeProvince));
    expect(late.accepted, isTrue);
    expect(war.isRunning, isFalse);
    expect(world.provinces[mine].owner, enemy);
  });

  test('AnOccupiedProvinceWithNoGarrisonThrowsTheOccupierOut', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final (int target, int holder) = neighbourProvince(simulation);
    expect(target, greaterThanOrEqualTo(0));
    CombatSystem.occupy(simulation, world.provinces[target], world.playerNation, holder);
    expect(world.provinces[target].controller, world.playerNation);

    for (int day = 0; day < OccupationResistance.revoltAt ~/ OccupationResistance.dailyRise + 1; day++) {
      OccupationResistance.daily(simulation);
    }

    expect(world.provinces[target].controller, holder);
    expect(world.provinces[target].resistance, 0);
  });

  test('AnArmyStandingInAnOccupiedProvinceHoldsItDown', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final (int target, int holder) = neighbourProvince(simulation);
    CombatSystem.occupy(simulation, world.provinces[target], world.playerNation, holder);

    Army? garrison;
    for (final Army army in world.armies) {
      if (army.nation == world.playerNation) {
        garrison = army;
        break;
      }
    }
    expect(garrison, isNotNull);
    garrison!.provinceId = target;

    for (int day = 0; day < 10; day++) {
      OccupationResistance.daily(simulation);
    }
    expect(world.provinces[target].controller, world.playerNation);
    expect(world.provinces[target].resistance, 0);
  });

  test('AClaimedProvinceResistsAtHalfTheRate', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final (int claimed, int holder) = neighbourProvince(simulation);
    simulation
        .apply(SimCommand(CommandType.claimProvince, world.playerNation, world.tick, provinceId: claimed));
    int plain = -1;
    for (int p = 0; p < world.provinces.length && plain < 0; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.controller != holder || province.owner != holder || p == claimed) continue;
      plain = p;
    }
    expect(plain, greaterThanOrEqualTo(0));
    CombatSystem.occupy(simulation, world.provinces[claimed], world.playerNation, holder);
    CombatSystem.occupy(simulation, world.provinces[plain], world.playerNation, holder);

    for (int day = 0; day < 10; day++) {
      OccupationResistance.daily(simulation);
    }
    expect(world.provinces[claimed].resistance, OccupationResistance.claimedRise * 10);
    expect(world.provinces[plain].resistance, OccupationResistance.dailyRise * 10);
  });

  test('AWarAndItsGoalSurviveASaveAndLoad', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final int enemy = tag('LBY');
    simulation.apply(SimCommand(CommandType.declareWar, world.playerNation, world.tick,
        targetNation: enemy, textId: WarGoal.tribute));

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), map);
    final War? war = loaded.findWar(world.playerNation, enemy);
    expect(war, isNotNull);
    expect(war!.goal, WarGoal.tribute);
    expect(war.startTick, world.tick);
  });

  test('AClaimSurvivesASaveAndLoad', () {
    final Simulation simulation = start();
    final WorldState world = simulation.world;
    final (int target, int _) = neighbourProvince(simulation);
    simulation
        .apply(SimCommand(CommandType.claimProvince, world.playerNation, world.tick, provinceId: target));

    final WorldState loaded = SaveCodec.readWorld(simulation.save(), map);
    expect(loaded.provinces[target].claimedBy, world.playerNation);
    expect(loaded.provinces[target].claimedSince, world.provinces[target].claimedSince);
  });
}
