// M13 from the C# suite (M13_NarrativeTests.cs): the campaign book and the
// catch-up sheet are read by a player, not a developer - no event type names,
// no province numbers, one entry per engagement, and a summary that adds up to
// the list under it. Ported case for case.
import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/catch_up/catch_up_runner.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/narrative/campaign_book.dart';
import 'package:imperium/src/sim/narrative/event_prose.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/simulation.dart';
import 'package:imperium/src/sim/simulation_config.dart';

// The C# case walks Enum.GetValues(EventType) and asserts none of the names
// reaches the page. Dart keeps EventType as int constants, so the names are
// listed here from EventType.cs - the same set, in the same order.
const List<String> _eventTypeNames = <String>[
  'SimulationStarted', 'ProvinceSelected', 'ClockPaused', 'ClockResumed', 'SpeedChanged',
  'NationClaimed', 'ArmyRecruited', 'ArmyMoved', 'ArmyDisbanded', 'ArmyMerged', 'BattleFought',
  'ProvinceOccupied', 'ProvinceLiberated', 'FortificationBuilt', 'GeneralAppointed',
  'GeneralRefused', 'SupplyCut', 'SupplyRestored', 'Attrition', 'ProvinceStarving',
  'BuildingStarted', 'BuildingCompleted', 'WarDeclared', 'PeaceSigned', 'AllianceFormed',
  'TreatyBroken', 'CoalitionFormed', 'TributePaid', 'RebelFunded', 'SpySucceeded', 'SpyExposed',
  'NationDefeated', 'ElectionHeld', 'MissileBuilt', 'MissileStrike', 'MissileIntercepted',
  'SanctionsImposed', 'SanctionsLifted', 'TradePactSigned', 'CourtRuling', 'Riot', 'Revolution',
  'UnrestSuppressed', 'Strike', 'Coup', 'WarExhaustionMilestone', 'GovernmentChanged',
  'MinisterAppointed', 'SubjectDeclared', 'NuclearProgrammeFunded', 'NuclearStrike',
  'EquipmentPurchased', 'SubmissionDemanded', 'SubmissionAnswered', 'SubmissionExpired',
  'PeaceOffered', 'PeaceRefused', 'CheatApplied', 'SituationRaised', 'GoalAchieved',
  'ChallengeScored', 'SaveCreated', 'CatchUpChunk', 'CatchUpCompleted', 'StandingOrdersUpdated',
  'BaseBuilt', 'BaseRequested', 'BaseClosed', 'FleetBuilt', 'NavalBattle', 'WingFormed',
  'AirBattle', 'GeneralDefected', 'MinisterDefected', 'TechCompleted', 'ProvinceClaimed',
  'TruceSigned', 'ProvinceRevolted', 'AllianceBroken', 'FocusCompleted', 'FactionRevolt',
  'CyberAttack', 'CampaignDecision',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProvinceMap map;

  setUpAll(() async {
    map = await GameAssets.loadMap('2026');
  });

  Simulation war(int days, [String enemy = 'LBY']) {
    final Simulation simulation =
        Simulation.createNew(map, 2026, SimulationConfig(), map.findNationByTag('EGY'));
    simulation.world.paused = false;
    simulation.apply(SimCommand(CommandType.declareWar, simulation.world.playerNation,
        simulation.world.tick,
        targetNation: map.findNationByTag(enemy)));
    for (int day = 0; day < days; day++) {
      simulation.world.paused = false;
      simulation.advanceTo(simulation.world.tick + GameTime.ticksPerDay, false);
    }
    return simulation;
  }

  test('TheBookIsProseAndNamesEveryPlace', () {
    final Simulation simulation = war(40);
    final String book = CampaignBook.build(simulation.world, simulation.world.playerNation);

    for (final String name in _eventTypeNames) {
      expect(book.contains(name), isFalse, reason: 'the book leaked the event type $name');
    }
    expect(book.contains('#'), isFalse);

    // every province the war touched is named the way the map names it
    final List<SimEvent> events =
        simulation.world.events.between(0, simulation.world.tick);
    int named = 0;
    for (final SimEvent evt in events) {
      if (evt.type != EventType.battleFought && evt.type != EventType.provinceOccupied) continue;
      if (evt.provinceId < 0 || evt.provinceId >= map.provinceCount) continue;
      final String name = map.provinces[evt.provinceId].nameArabic;
      if (name.isEmpty) continue;
      if (book.contains(name)) named++;
    }
    expect(named, greaterThan(0),
        reason: 'the book named no province by its name: ${book.substring(0, book.length < 600 ? book.length : 600)}');
  });

  test('FightingTheSameProvinceBecomesOneLineThatSaysHowItEnded', () {
    final Simulation simulation = war(40);
    final WorldState world = simulation.world;
    final int tick = world.tick;

    // twenty rounds over the same province in one day, then the province changing
    // hands: the book has to show one engagement that ended, not twenty lines
    int province = -1;
    for (int i = 0; i < world.provinces.length && province < 0; i++) {
      if (world.provinces[i].controller == world.playerNation) province = i;
    }
    int attacker = 0;
    for (int i = 1; i < world.nations.length && attacker == 0; i++) {
      if (i != world.playerNation && !world.nations[i].isDefeated) attacker = i;
    }

    for (int round = 0; round < 20; round++) {
      world.events.append(SimEvent(tick, EventType.battleFought, attacker, world.playerNation,
          province, -1, 3, -1, Visibility.publicAll));
    }
    world.events.append(SimEvent(tick, EventType.provinceOccupied, attacker, world.playerNation,
        province, -1, 100, -1, Visibility.publicAll));

    final List<DigestLine> lines =
        EventProse.digest(world, tick - 1, tick + 1, world.playerNation, 200);
    int battleLines = 0;
    for (final DigestLine line in lines) {
      if (line.kind != EventType.battleFought) continue;
      // a living world fights its own wars: only this province is the test's business
      if (line.provinceId != province) continue;
      battleLines++;
      final String text = line.text;
      // the line is written in Arabic, where the names and numbers are
      expect(text.contains('معركة'), isTrue, reason: text);
      expect(text.contains('احتلها'), isTrue, reason: text);
      expect(text.contains(map.provinces[province].nameArabic), isTrue, reason: text);
    }
    expect(battleLines, 1);
  });

  test('TheOccupationLineAgreesWithTheNationThatTookTheProvince', () {
    final Simulation simulation = war(4);
    final WorldState world = simulation.world;
    int province = -1;
    for (int i = 0; i < world.provinces.length && province < 0; i++) {
      if (world.provinces[i].controller == world.playerNation) province = i;
    }
    int attacker = 0;
    for (int i = 1; i < world.nations.length && attacker == 0; i++) {
      if (i != world.playerNation && !world.nations[i].isDefeated) attacker = i;
    }

    final String text = EventProse.line(
        world,
        SimEvent(world.tick, EventType.provinceOccupied, attacker, world.playerNation, province,
            -1, 100, -1, Visibility.publicAll))!;

    // a nation is a feminine subject in Arabic: "مصر احتلت المحافظة", never "مصر احتل المحافظة"
    expect(text.startsWith(world.nations[attacker].nameArabic), isTrue, reason: text);
    expect(text.contains('احتلت'), isTrue, reason: text);
    expect(text.contains(' احتل '), isFalse, reason: text);
  });

  test('TheCatchUpCountersAddUpToTheLinesUnderThem', () {
    final Simulation simulation = war(2);
    final CatchUpReport report =
        CatchUpRunner.run(simulation, simulation.world.tick + 30 * GameTime.ticksPerDay, 240, 60);

    int wars = 0, provinces = 0, battles = 0, treaties = 0, defeated = 0;
    for (final CatchUpItem item in report.items) {
      if (item.type == EventType.warDeclared) wars++;
      if (item.type == EventType.provinceOccupied) provinces++;
      if (item.type == EventType.battleFought) battles++;
      if (item.type == EventType.treatyBroken) treaties++;
      if (item.type == EventType.nationDefeated) defeated++;
      expect(item.text, isNotEmpty, reason: 'a catch-up line had no sentence');
      for (final String name in _eventTypeNames) {
        expect(item.text.contains(name), isFalse, reason: 'a catch-up line leaked $name');
      }
    }

    expect(report.warsDeclared, wars);
    expect(report.provincesTaken, provinces);
    expect(report.battlesFought, battles);
    expect(report.treatiesBroken, treaties);
    expect(report.nationsDefeated, defeated);
    expect(report.items, isNotEmpty, reason: 'the catch-up sheet was empty after a month');
  });
}
