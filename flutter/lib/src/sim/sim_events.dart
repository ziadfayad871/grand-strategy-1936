// Port of src/GrandStrategy.Sim/Events/*.cs and src/GrandStrategy.Sim/Ai/DecisionLog.cs.
import '../serialization/byte_io.dart';

/// Numeric values are stable: they are written into saves. A class of int
/// constants (not a Dart enum) because C# defines 77 twice (GeneralDefected,
/// TechCompleted).
class EventType {
  static const int simulationStarted = 1;
  static const int provinceSelected = 2;
  static const int clockPaused = 3;
  static const int clockResumed = 4;
  static const int speedChanged = 5;
  static const int nationClaimed = 6;
  static const int armyRecruited = 10;
  static const int armyMoved = 11;
  static const int armyDisbanded = 12;
  static const int armyMerged = 13;
  static const int battleFought = 14;
  static const int provinceOccupied = 15;
  static const int provinceLiberated = 16;
  static const int fortificationBuilt = 17;
  static const int generalAppointed = 18;
  static const int generalRefused = 19;
  static const int supplyCut = 20;
  static const int supplyRestored = 21;
  static const int attrition = 22;
  static const int provinceStarving = 23;
  static const int buildingStarted = 24;
  static const int buildingCompleted = 25;
  static const int warDeclared = 30;
  static const int peaceSigned = 31;
  static const int allianceFormed = 32;
  static const int treatyBroken = 33;
  static const int coalitionFormed = 34;
  static const int tributePaid = 35;
  static const int rebelFunded = 36;
  static const int spySucceeded = 37;
  static const int spyExposed = 38;
  static const int nationDefeated = 39;
  static const int electionHeld = 84;
  static const int missileBuilt = 85;
  static const int missileStrike = 86;
  static const int missileIntercepted = 87;
  static const int sanctionsImposed = 88;
  static const int sanctionsLifted = 89;
  static const int tradePactSigned = 90;
  static const int tradeRouteEstablished = 95;
  static const int tradeRouteDissolved = 96;
  static const int courtRuling = 91;
  static const int riot = 92;
  static const int revolution = 93;
  static const int unrestSuppressed = 94;
  static const int strike = 40;
  static const int coup = 41;
  static const int warExhaustionMilestone = 42;
  static const int governmentChanged = 43;
  static const int ministerAppointed = 44;
  static const int subjectDeclared = 45;
  static const int nuclearProgrammeFunded = 46;
  static const int nuclearStrike = 47;
  static const int equipmentPurchased = 48;
  static const int submissionDemanded = 49;
  static const int submissionAnswered = 53;
  static const int submissionExpired = 54;
  static const int peaceOffered = 55;
  static const int peaceRefused = 56;
  static const int cheatApplied = 57;
  static const int situationRaised = 50;
  static const int goalAchieved = 51;
  static const int challengeScored = 52;
  static const int saveCreated = 60;
  static const int catchUpChunk = 61;
  static const int catchUpCompleted = 62;
  static const int standingOrdersUpdated = 63;
  static const int baseBuilt = 70;
  static const int baseRequested = 71;
  static const int baseClosed = 72;
  static const int fleetBuilt = 73;
  static const int navalBattle = 74;
  static const int wingFormed = 75;
  static const int airBattle = 76;
  static const int generalDefected = 77;
  static const int ministerDefected = 78;
  static const int techCompleted = 77;
  static const int provinceClaimed = 79;
  static const int truceSigned = 80;
  static const int provinceRevolted = 81;
  static const int allianceBroken = 82;
  static const int focusCompleted = 83;
  static const int factionRevolt = 95;
  static const int cyberAttack = 96;
  static const int campaignDecision = 97;
}

class VisibilityScope {
  static const int publicScope = 0;
  static const int nationOnly = 1;
  static const int playerOnly = 2;
}

class Visibility {
  final int scope;
  final int nation;

  const Visibility(this.scope, this.nation);

  static const Visibility publicAll = Visibility(VisibilityScope.publicScope, 0);

  static Visibility forNation(int nation) => Visibility(VisibilityScope.nationOnly, nation);

  static Visibility forPlayer(int nation) => Visibility(VisibilityScope.playerOnly, nation);

  bool isVisibleTo(int other) {
    switch (scope) {
      case VisibilityScope.publicScope:
        return true;
      case VisibilityScope.nationOnly:
        return nation == other;
      case VisibilityScope.playerOnly:
        return nation == other;
      default:
        return false;
    }
  }
}

class SimEvent {
  final int tick;
  final int type;
  final int actor;
  final int target;
  final int provinceId;
  final int armyId;
  final int value;
  final int causeDecisionId;
  final Visibility visibility;

  const SimEvent(this.tick, this.type, this.actor, this.target, this.provinceId, this.armyId, this.value,
      this.causeDecisionId, this.visibility);

  factory SimEvent.simple(int tick, int type, int actor, {int provinceId = -1, int value = 0}) =>
      SimEvent(tick, type, actor, 0, provinceId, -1, value, -1, Visibility.publicAll);

  @override
  String toString() => 't$tick $type actor=$actor target=$target prov=$provinceId army=$armyId '
      'value=$value cause=$causeDecisionId vis=${visibility.scope}';
}

/// The single append-only log. Port of EventLog.cs.
class EventLog {
  final List<SimEvent> _events = [];

  int get count => _events.length;

  SimEvent operator [](int index) => _events[index];

  List<SimEvent> get all => List.unmodifiable(_events);

  void append(SimEvent evt) => _events.add(evt);

  List<SimEvent> since(int tick) {
    final List<SimEvent> result = [];
    for (final SimEvent evt in _events) {
      if (evt.tick >= tick) result.add(evt);
    }
    return result;
  }

  List<SimEvent> between(int fromTick, int toTick) =>
      _events.where((SimEvent e) => e.tick >= fromTick && e.tick <= toTick).toList();

  List<SimEvent> forProvince(int provinceId) =>
      _events.where((SimEvent e) => e.provinceId == provinceId).toList();

  List<SimEvent> ofType(int type) => _events.where((SimEvent e) => e.type == type).toList();

  List<SimEvent> visibleTo(int nation, int max) {
    final List<SimEvent> result = [];
    for (int i = _events.length - 1; i >= 0 && result.length < max; i--) {
      if (_events[i].visibility.isVisibleTo(nation)) result.add(_events[i]);
    }
    return result;
  }

  int countVisibleTo(int nation) =>
      _events.where((SimEvent e) => e.visibility.isVisibleTo(nation)).length;

  void write(ByteWriter writer) {
    writer.writeVarUInt(_events.length);
    for (final SimEvent evt in _events) {
      writer.writeInt64(evt.tick);
      writer.writeUInt16(evt.type);
      writer.writeByte(evt.actor);
      writer.writeByte(evt.target);
      writer.writeVarInt(evt.provinceId);
      writer.writeVarInt(evt.armyId);
      writer.writeVarInt(evt.value);
      writer.writeVarInt(evt.causeDecisionId);
      writer.writeByte(evt.visibility.scope);
      writer.writeByte(evt.visibility.nation);
    }
  }

  static EventLog read(ByteReader reader) {
    final EventLog log = EventLog();
    final int count = reader.readVarUInt();
    for (int i = 0; i < count; i++) {
      final int tick = reader.readInt64();
      final int type = reader.readUInt16();
      final int actor = reader.readByte();
      final int target = reader.readByte();
      final int province = reader.readVarInt();
      final int army = reader.readVarInt();
      final int value = reader.readVarInt();
      final int cause = reader.readVarInt();
      final int scope = reader.readByte();
      final int nation = reader.readByte();
      log.append(SimEvent(tick, type, actor, target, province, army, value, cause, Visibility(scope, nation)));
    }
    return log;
  }
}

class ActionType {
  static const int idle = 0;
  static const int attackProvince = 1;
  static const int moveArmy = 2;
  static const int recruitArmy = 3;
  static const int buildFortification = 4;
  static const int offerPeace = 5;
  static const int proposeAlliance = 6;
  static const int fundRebels = 7;
  static const int runSpyMission = 8;
  static const int raiseTaxes = 9;
  static const int lowerTaxes = 10;
  static const int mergeArmies = 11;
  static const int buyEquipment = 12;
  static const int fundNuclear = 13;
  static const int buildBuilding = 15;
  static const int declareWar = 17;
}

class ScoreFactor {
  static const int none = 0;
  static const int forceBalance = 1;
  static const int provinceWealth = 2;
  static const int noAlly = 3;
  static const int borderPressure = 4;
  static const int revenge = 5;
  static const int tradeValue = 6;
  static const int caution = 7;
  static const int supplyRisk = 8;
  static const int coalitionRisk = 9;
  static const int warExhaustion = 10;
  static const int enemyWeakness = 11;
  static const int distance = 12;
  static const int fortification = 13;
  static const int reputation = 14;
  static const int treasury = 15;
  static const int manpower = 16;
  static const int allySupport = 17;
  static const int betrayalMemory = 18;
  static const int goalAlignment = 19;
  static const int aggression = 20;
  static const int workerDiscontent = 21;
}

class ScoreContribution {
  final int factor;
  final double rawValue;
  final double weight;
  final double points;

  const ScoreContribution(this.factor, this.rawValue, this.weight, this.points);
}

class ScoredAlternative {
  final int action;
  final int targetNation;
  final int targetProvince;
  final double score;

  const ScoredAlternative(this.action, this.targetNation, this.targetProvince, this.score);
}

class DecisionRecord {
  int id = 0;
  int tick = 0;
  int nation = 0;
  int action = 0;
  int targetNation = 0;
  int targetProvince = -1;
  double score = 0;
  double weightAggression = 0;
  double weightCaution = 0;
  double weightTrade = 0;
  double weightRevenge = 0;
  List<ScoreContribution> factors = [];
  List<ScoredAlternative> alternatives = [];
  bool chosen = false;
}

/// Every scored decision, persisted. Port of DecisionLog.cs.
class DecisionLog {
  final List<DecisionRecord> _records = [];
  final Map<int, DecisionRecord> _byId = {};
  final Map<int, List<DecisionRecord>> _byNation = {};
  int nextId = 0;

  int get count => _records.length;

  List<DecisionRecord> get all => List.unmodifiable(_records);

  void add(DecisionRecord record) {
    if (record.id <= 0) {
      record.id = ++nextId;
    } else if (record.id > nextId) {
      nextId = record.id;
    }
    _records.add(record);
    _byId[record.id] = record;
    _byNation.putIfAbsent(record.nation, () => []).add(record);
  }

  DecisionRecord? byId(int id) => _byId[id];

  List<DecisionRecord> forNation(int nation) => _byNation[nation] ?? [];

  DecisionRecord? latestAgainst(int nation, int target, int action) {
    final List<DecisionRecord> list = forNation(nation);
    for (int i = list.length - 1; i >= 0; i--) {
      if (list[i].targetNation == target && (action == ActionType.idle || list[i].action == action)) {
        return list[i];
      }
    }
    return null;
  }

  DecisionRecord? latestFor(int nation) {
    final List<DecisionRecord> list = forNation(nation);
    return list.isEmpty ? null : list.last;
  }

  List<DecisionRecord> between(int fromTick, int toTick) =>
      _records.where((DecisionRecord r) => r.tick >= fromTick && r.tick <= toTick).toList();

  void write(ByteWriter writer) {
    writer.writeVarUInt(_records.length);
    for (final DecisionRecord r in _records) {
      writer.writeVarInt(r.id);
      writer.writeInt64(r.tick);
      writer.writeByte(r.nation);
      writer.writeByte(r.action);
      writer.writeByte(r.targetNation);
      writer.writeVarInt(r.targetProvince);
      writer.writeSingle(r.score);
      writer.writeSingle(r.weightAggression);
      writer.writeSingle(r.weightCaution);
      writer.writeSingle(r.weightTrade);
      writer.writeSingle(r.weightRevenge);
      writer.writeBool(r.chosen);
      writer.writeVarUInt(r.factors.length);
      for (final ScoreContribution f in r.factors) {
        writer.writeByte(f.factor);
        writer.writeSingle(f.rawValue);
        writer.writeSingle(f.weight);
        writer.writeSingle(f.points);
      }
      writer.writeVarUInt(r.alternatives.length);
      for (final ScoredAlternative a in r.alternatives) {
        writer.writeByte(a.action);
        writer.writeByte(a.targetNation);
        writer.writeVarInt(a.targetProvince);
        writer.writeSingle(a.score);
      }
    }
  }

  static DecisionLog read(ByteReader reader) {
    final DecisionLog log = DecisionLog();
    final int count = reader.readVarUInt();
    for (int i = 0; i < count; i++) {
      final DecisionRecord r = DecisionRecord();
      r.id = reader.readVarInt();
      r.tick = reader.readInt64();
      r.nation = reader.readByte();
      r.action = reader.readByte();
      r.targetNation = reader.readByte();
      r.targetProvince = reader.readVarInt();
      r.score = reader.readSingle();
      r.weightAggression = reader.readSingle();
      r.weightCaution = reader.readSingle();
      r.weightTrade = reader.readSingle();
      r.weightRevenge = reader.readSingle();
      r.chosen = reader.readBool();
      final int factors = reader.readVarUInt();
      r.factors = [];
      for (int k = 0; k < factors; k++) {
        final int factor = reader.readByte();
        final double raw = reader.readSingle();
        final double weight = reader.readSingle();
        final double points = reader.readSingle();
        r.factors.add(ScoreContribution(factor, raw, weight, points));
      }
      final int alternatives = reader.readVarUInt();
      r.alternatives = [];
      for (int k = 0; k < alternatives; k++) {
        final int action = reader.readByte();
        final int target = reader.readByte();
        final int province = reader.readVarInt();
        final double score = reader.readSingle();
        r.alternatives.add(ScoredAlternative(action, target, province, score));
      }
      log.add(r);
    }
    return log;
  }
}
