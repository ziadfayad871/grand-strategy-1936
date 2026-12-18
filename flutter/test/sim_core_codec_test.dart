import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/assets/game_assets.dart';
import 'package:imperium/src/map/province_map.dart';
import 'package:imperium/src/sim/commands.dart';
import 'package:imperium/src/sim/save_codec.dart';
import 'package:imperium/src/sim/sim_events.dart';
import 'package:imperium/src/sim/sim_model.dart';
import 'package:imperium/src/sim/world_tables.dart';

WorldState _sampleWorld() {
  final WorldState w = WorldState()
    ..seed = 42
    ..rngState = 1234567
    ..tick = 720
    ..lastCheckpointTick = 500
    ..paused = true
    ..cheatsEnabled = false
    ..difficultyLevel = 2
    ..speed = 3
    ..playerNation = 1
    ..selectedProvince = 5
    ..nextArmyId = 3
    ..nextTreatyId = 1
    ..nextGeneralId = 4
    ..nextLoanId = 1
    ..nextBaseId = 2
    ..nextFleetId = 1
    ..nextWingId = 1;
  w.selectedProvinces.addAll([2, 5]);
  w.nations = [
    NationState()
      ..id = 0
      ..tag = '---'
      ..name = 'Neutral'
      ..nameArabic = 'محايد',
    NationState()
      ..id = 1
      ..tag = 'EGY'
      ..name = 'Egypt'
      ..nameArabic = 'مصر'
      ..capitalProvince = 0
      ..treasury = 120
      ..manpower = 60
      ..stability = 70
      ..taxRate = 30
      ..government = Government.republic
      ..weights = NationWeights(0.3, 0.4, 0.5, 0.2)
      ..allies = [2]
      ..atWarWith = [2]
      ..goal = const ScenarioGoal(2, 4, -1)
      ..tradeIncome = 7
      ..autoBuild = true
      ..autoBuildReserve = 60
      ..researchTech = 3
      ..researchProgress = 24
      ..techs = [1, 3],
    NationState()
      ..id = 2
      ..tag = 'LBY'
      ..name = 'Libya'
      ..nameArabic = 'ليبيا',
  ];
  w.nations[1].grievances[2] = 60;
  w.nations[1].ministers[0] = Minister(55, 65);
  w.provinces = [
    ProvinceState()
      ..id = 0
      ..name = 'Cairo'
      ..nameArabic = 'القاهرة'
      ..owner = 1
      ..controller = 1
      ..population = 500
      ..wealth = 4
      ..supplyLevel = 100
      ..isCapital = true
      ..memory = [const ProvinceMemoryEntry(10, ProvinceMemoryKind.battle, 1, 2, 3)]
      ..claimedBy = 2
      ..claimedSince = 9
      ..resistance = 12,
  ];
  w.armies.add(Army()
    ..id = 1
    ..nation = 1
    ..provinceId = 0
    ..strength = 8
    ..morale = 80
    ..supply = 100
    ..stance = ArmyStance.defensive
    ..fuel = 70
    ..tanks = 2
    ..planes = 1
    ..frontTile = -1);
  w.treaties.add(Treaty()
    ..id = 1
    ..kind = TreatyKind.nonAggression
    ..a = 1
    ..b = 2
    ..sinceTick = 100
    ..expiryTick = -1
    ..brokenBy = 255);
  w.generals.add(General()
    ..id = 1
    ..nation = 1
    ..nameKey = 'g1'
    ..skill = 60
    ..loyalty = 70
    ..battles = 2);
  w.supplyDistance = [0, 1, 2];
  w.resizeRelations();
  w.setRelation(1, 2, -45);
  w.embassies.add(Embassy()
    ..owner = 1
    ..host = 2
    ..sinceTick = 200);
  w.press.add(PressItem()
    ..nation = 1
    ..kind = PressSystemKind.war
    ..heat = 30
    ..sinceTick = 300);
  w.sanctions.add(Sanction()
    ..imposer = 1
    ..target = 2
    ..sinceTick = 5);
  w.tradePacts.add(TradePact()
    ..first = 1
    ..second = 2
    ..sinceTick = 8);
  w.loans.add(Loan()
    ..id = 1
    ..lender = 0
    ..borrower = 1
    ..principal = 100
    ..outstanding = 80
    ..ratePermille = 50
    ..termMonths = 24
    ..monthlyPayment = 5
    ..originatedTick = 10
    ..kind = 2);
  w.bases.add(MilitaryBase()
    ..id = 1
    ..provinceId = 0
    ..owner = 1
    ..host = 1
    ..kind = 1
    ..name = 'Army base'
    ..builtTick = 4);
  w.fleets.add(Fleet()
    ..id = 1
    ..nation = 1
    ..provinceId = 0
    ..ships = 4
    ..strength = 60
    ..mission = 1);
  w.airWings.add(AirWing()
    ..id = 1
    ..nation = 1
    ..provinceId = 0
    ..planes = 5
    ..mission = 2);
  w.wars.add(War()
    ..id = 1
    ..attacker = 1
    ..defender = 2
    ..startTick = 50
    ..goal = WarGoal.conquest
    ..goalProvince = 0);
  w.nations[1].frontActive = true;
  w.nations[1].frontTiles = [0];
  w.events.append(SimEvent(0, EventType.simulationStarted, 1, 0, -1, -1, 1, -1, Visibility.publicAll));
  w.events.append(SimEvent(720, EventType.warDeclared, 1, 2, -1, -1, 0, -1, Visibility.forNation(1)));
  final DecisionRecord r = DecisionRecord()
    ..id = 1
    ..tick = 100
    ..nation = 1
    ..action = ActionType.declareWar
    ..targetNation = 2
    ..targetProvince = -1
    ..score = 42.5
    ..weightAggression = 0.3
    ..weightCaution = 0.4
    ..weightTrade = 0.5
    ..weightRevenge = 0.2
    ..chosen = true
    ..factors = [const ScoreContribution(ScoreFactor.forceBalance, 1.5, 0.3, 0.45)]
    ..alternatives = [const ScoredAlternative(ActionType.declareWar, 2, -1, 42.5)];
  w.decisions.add(r);
  return w;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SaveCodec writes and reads version 39 save with checksum', () {
    final WorldState world = _sampleWorld();
    final Uint8List bytes = SaveCodec.write(world);
    expect(bytes.length, greaterThan(24));
    expect(bytes[0], 0x47);
    expect(bytes[2], 0x53); // GSSV
    final WorldState back = SaveCodec.readWorld(bytes, null);
    expect(back.seed, 42);
    expect(back.rngState, 1234567);
    expect(back.tick, 720);
    expect(back.selectedProvinces, [2, 5]);
    expect(back.nations.length, 3);
    expect(back.nations[2].tag, 'LBY');
    expect(back.nations[1].tag, 'EGY');
    expect(back.nations[1].nameArabic, 'مصر');
    expect(back.nations[1].government, Government.republic);
    expect(back.nations[1].goal.kind, 2);
    expect(back.nations[1].grievances[2], 60);
    expect(back.nations[1].ministers[0].competence, 55);
    expect(back.nations[1].ministers[0].loyalty, 65);
    expect(back.nations[1].weights.trade, 0.5);
    expect(back.nations[1].allies, [2]);
    expect(back.nations[1].frontTiles, [0]);
    expect(back.provinces[0].nameArabic, 'القاهرة');
    expect(back.provinces[0].memory.single.value, 3);
    expect(back.provinces[0].claimedBy, 2);
    expect(back.provinces[0].resistance, 12);
    expect(back.armies.single.fuel, 70);
    expect(back.armies.single.tanks, 2);
    expect(back.treaties.single.kind, TreatyKind.nonAggression);
    expect(back.generals.single.nameKey, 'g1');
    expect(back.supplyDistance, [0, 1, 2]);
    expect(back.relation(1, 2), -45);
    expect(back.relation(2, 1), -45);
    expect(back.embassies.single.sinceTick, 200);
    expect(back.press.single.heat, 30);
    expect(back.sanctions.single.sinceTick, 5);
    expect(back.tradePacts.single.sinceTick, 8);
    expect(back.loans.single.outstanding, 80);
    expect(back.bases.single.name, 'Army base');
    expect(back.fleets.single.ships, 4);
    expect(back.airWings.single.planes, 5);
    expect(back.wars.single.goal, WarGoal.conquest);
    expect(back.events.count, 2);
    expect(back.events[1].visibility.nation, 1);
    expect(back.decisions.count, 1);
    expect(back.decisions.all.single.factors.single.points, closeTo(0.45, 1e-6));
    expect(back.decisions.all.single.alternatives.single.score, closeTo(42.5, 1e-4));
    expect(back.nextArmyId, 3);
    expect(back.nations[1].techs, [1, 3]);
  });

  test('a corrupted save is refused', () {
    final Uint8List bytes = SaveCodec.write(_sampleWorld());
    final Uint8List bad = Uint8List.fromList(bytes);
    bad[30] ^= 0xFF;
    expect(() => SaveCodec.readWorld(bad, null), throwsStateError);
  });

  test('CommandCodec round-trips single commands and batches', () {
    final SimCommand c = SimCommand(CommandType.moveArmy, 3, 720,
        targetNation: 4, provinceId: 11, armyId: 7, amount: 25, textId: 99);
    expect(CommandCodec.decode(CommandCodec.encode(c)), c);
    final List<SimCommand> batch = [
      SimCommand.select(1, 42, 10),
      SimCommand(CommandType.recruitArmy, 1, 10, amount: 5),
      c,
    ];
    expect(CommandCodec.decodeBatch(CommandCodec.encodeBatch(batch)), batch);
    expect(SimCommand.select(1, 5, 0).provinceId, 5);
    expect(SimCommand.select(1, 5, 0).armyId, -1);
  });

  test('EventLog applies visibility and filters', () {
    final EventLog log = EventLog();
    log.append(SimEvent.simple(1, EventType.clockPaused, 1));
    log.append(SimEvent(2, EventType.spySucceeded, 1, 2, 5, -1, 0, -1, Visibility.forNation(1)));
    log.append(SimEvent(3, EventType.provinceSelected, 2, 0, 5, -1, 0, -1, Visibility.forPlayer(2)));
    expect(log.count, 3);
    expect(log.visibleTo(1, 10).map((SimEvent e) => e.type).toList(), [EventType.spySucceeded, EventType.clockPaused]);
    expect(log.visibleTo(2, 10).length, 2); // public + player-2
    expect(log.countVisibleTo(3), 1);
    expect(log.forProvince(5).length, 2);
    expect(log.since(2).length, 2);
    expect(log.between(1, 2).length, 2);
  });

  test('World tables build the 2026 blocs and bodies from the real map', () async {
    final ProvinceMap map = await GameAssets.loadMap('2026');
    final WorldState world = WorldState()..nations = List<NationState>.generate(map.nations.length, (_) => NationState());
    final List<Alliance> alliances = Alliances.build(map);
    expect(alliances.map((Alliance a) => a.nameArabic).toList(), contains('NATO'));
    expect(alliances.every((Alliance a) => a.members.length >= 2), isTrue);
    final List<Organization> orgs = Organizations.build(map);
    expect(orgs.any((Organization o) => o.id == 'UN' && o.canSanction), isTrue);
    expect(orgs.any((Organization o) => o.id == 'AU' && o.suspended.isNotEmpty), isTrue);
    final Organization un = orgs.firstWhere((Organization o) => o.id == 'UN');
    expect(un.members.length, inInclusiveRange(180, 200));
    expect(Alliances.power(world, alliances.first), 0);
    expect(world.organizationsOf(1), isEmpty);
  });

  test('World tables build the 1936 blocs and bodies from the real map', () async {
    final ProvinceMap map = await GameAssets.loadMap('1936');
    final List<Alliance> alliances = Alliances.build(map);
    expect(alliances.any((Alliance a) => a.nameArabic == 'Axis'), isTrue);
    final List<Organization> orgs = Organizations.build(map);
    expect(orgs.map((Organization o) => o.id).toList(), ['LON', 'BIS']);
    expect(orgs.first.members.length, greaterThan(40));
  });
}

class PressSystemKind {
  static const int war = 1;
}
