// Port of src/GrandStrategy.Sim/World/*.cs (state classes, enums and constants).
import 'dart:typed_data';

import '../map/province_definition.dart' show ReligionSlot;
import 'sim_events.dart';

/// Numeric constants, kept as int so a save byte is the same value as C#.
class ArmyStance {
  static const int defensive = 0;
  static const int aggressive = 1;
  static const int foraging = 2;
  static const int retreating = 3;
}

class TreatyKind {
  static const int alliance = 1;
  static const int nonAggression = 2;
  static const int peace = 3;
  static const int trade = 4;
  static const int tribute = 5;
  static const int truce = 6;
}

class WarGoal {
  static const int recover = 0;
  static const int conquest = 1;
  static const int tribute = 2;
  static const int puppet = 3;
  static const int punish = 4;
}

class Government {
  static const int monarchy = 0;
  static const int republic = 1;
  static const int dictatorship = 2;
  static const int theocracy = 3;
}


class SubjectKind {
  static const int independent = 0;
  static const int vassal = 1;
  static const int protectorate = 2;
}







class ProvinceMemoryKind {
  static const int occupied = 1;
  static const int liberated = 2;
  static const int battle = 3;
  static const int massacred = 4;
  static const int starved = 5;
  static const int fortified = 6;
  static const int capitalHeld = 7;
}

class GoalKind {
  static const int none = 0;
  static const int surviveYears = 1;
  static const int captureProvinces = 2;
  static const int controlRegion = 3;
  static const int reachTreasury = 4;
  static const int breakCoalition = 5;
}

class NationWeights {
  double aggression;
  double caution;
  double trade;
  double revenge;

  NationWeights([this.aggression = 0, this.caution = 0, this.trade = 0, this.revenge = 0]);
}

class Minister {
  int competence;
  int loyalty;

  Minister([this.competence = 0, this.loyalty = 0]);
}

class ScenarioGoal {
  final int kind;
  final int target;
  final int deadlineTick;

  const ScenarioGoal(this.kind, this.target, this.deadlineTick);

  static const ScenarioGoal none = ScenarioGoal(0, 0, -1);
}

class StandingOrders {
  bool defend = true;
  bool attackWhenStronger = true;
  bool recruitWhenRich = true;
  int aggressionOverride = 0;
  int minimumGarrison = 1;
}

class NationState {
  int id = 0;
  String tag = '';
  String name = '';
  String nameArabic = '';
  int capitalProvince = 0;
  int treasury = 0;
  int food = 0;
  int water = 0;
  int goods = 0;
  int weapons = 0;
  int tradeIncome = 0;
  /// What the trade routes paid this month, kept apart from the chokepoints' money.
  int routeIncome = 0;
  List<int> tradeRoutes = [];
  bool autoBuild = false;
  int autoBuildReserve = 60;
  bool autoArmy = false;
  int manpower = 0;
  int stability = 0;
  List<int> factionMood = [55, 55, 55, 55];
  List<int> factionInfluence = [40, 40, 40, 40];
  int warExhaustion = 0;
  int taxRate = 0;
  int educationSpend = 10;
  int healthSpend = 10;
  int interestRate = 8;
  int tariffRate = 15;
  int inflation = 0;
  List<int> inflationHistory = [];
  int government = Government.monarchy;
  int missilesShort = 0;
  int missilesLong = 0;
  int rulingParty = 0;
  List<int> partyShare = [40, 30, 20, 10];
  int nextElectionTick = 0;
  int stateReligion = 0;
  int nuclearProgress = 0;
  bool hasWarhead = false;
  List<Minister> ministers = List<Minister>.generate(4, (_) => Minister());
  int subject = SubjectKind.independent;
  int overlord = 255;
  int pendingDemandFrom = 255;
  int demandExpiresTick = 0;
  int pendingPeaceFrom = 255;
  int peaceExpiresTick = 0;
  NationWeights weights = NationWeights();
  bool isPlayer = false;
  bool isHumanControlled = false;
  bool isAway = false;
  Uint8List grievances = Uint8List(256);
  bool isDefeated = false;
  int defeatedTick = 0;
  int treatyBreaks = 0;
  int allyBetrayals = 0;
  int provincesTaken = 0;
  int warsDeclared = 0;
  ScenarioGoal goal = ScenarioGoal.none;
  bool goalAchieved = false;
  List<int> frontTiles = [];
  bool frontActive = false;
  List<int> armyIds = [];
  List<int> allies = [];
  List<int> atWarWith = [];
  StandingOrders standing = StandingOrders();
  int researchTech = 0;
  int researchProgress = 0;
  List<int> techs = [];
  int pressMuzzles = 0;
  int focusId = 0;
  int focusProgress = 0;
  int focusesDone = 0;

  bool isAtWarWithAny() => atWarWith.isNotEmpty;

  void reputationLoss() {
    treatyBreaks++;
  }

  bool isAtWarWith(int other) => atWarWith.contains(other);

  bool isAlliedWith(int other) => allies.contains(other);

  double reputationScore() {
    double score = 1.0 - (treatyBreaks * 0.18 + allyBetrayals * 0.30 + pressMuzzles * 0.06);
    return score < 0 ? 0 : score;
  }

  List<int> getTradeRoutes() => List.unmodifiable(tradeRoutes);
  void addTradeRoute(int targetNation) {
    if (!tradeRoutes.contains(targetNation) && !isAtWarWith(targetNation)) {
      tradeRoutes.add(targetNation);
    }
  }
  void removeTradeRoute(int targetNation) {
    tradeRoutes.remove(targetNation);
  }
}

class ProvinceMemoryEntry {
  final int tick;
  final int kind;
  final int actor;
  final int victim;
  final int value;

  const ProvinceMemoryEntry(this.tick, this.kind, this.actor, this.victim, this.value);
}

class ProvinceState {
  int id = 0;
  String nameArabic = '';
  String name = '';
  int owner = 0;
  int controller = 0;
  int fortification = 0;
  int unrest = 0;
  int supplyLevel = 0;
  int population = 0;
  int wealth = 0;
  Uint8List religion = Uint8List(ReligionSlot.count);
  int building = 0;
  int buildProgress = 0;
  int literacy = 0;
  int health = 40;
  int food = 0;
  int water = 0;
  int goods = 0;
  int weapons = 0;
  int growthPermille = 0;
  int growthReason = 0;
  int occupiedSince = -1;
  int occupiedFrom = 255;
  int claimedBy = 255;
  int claimedSince = -1;
  int resistance = 0;
  List<ProvinceMemoryEntry> memory = [];
  bool isCapital = false;

  bool get isOccupied => controller != owner;
}

/// A province training troops over several months, the way the old game shows
/// it: a target size, how many are ready so far, and what each month adds.
class RecruitOrder {
  int provinceId = 0;
  int nation = 0;
  int target = 0;
  int ready = 0;
  int perTurn = 0;
  /// Province the finished troops march to, or -1 to leave them where they are.
  int moveTo = -1;
  int startedTick = 0;

  int get remaining => target - ready;

  int get turnsLeft => perTurn <= 0 ? 99 : (remaining + perTurn - 1) ~/ perTurn;
}

class Army {
  static const int fuelCapacity = 100;

  int id = 0;
  int nation = 0;
  int provinceId = 0;
  int strength = 0;
  int morale = 0;
  int supply = 0;
  int stance = ArmyStance.defensive;
  int moveTarget = -1;
  bool useRoads = true;
  int moveProgress = 0;
  int generalId = -1;
  int experience = 0;
  int createdTick = 0;
  int fuel = fuelCapacity;
  bool fastPace = false;
  int tanks = 0;
  int planes = 0;
  int frontTile = -1;

  double get equipmentMultiplier {
    final double bonus = 1.0 + tanks * 0.02 + planes * 0.05;
    return bonus > 2.0 ? 2.0 : bonus;
  }

  bool get isMoving => moveTarget >= 0;
}

class General {
  int id = 0;
  int nation = 0;
  String nameKey = '';
  int skill = 0;
  int loyalty = 0;
  int battles = 0;
  bool refused = false;
}

class Treaty {
  int id = 0;
  int kind = 0;
  int a = 0;
  int b = 0;
  int sinceTick = 0;
  int expiryTick = -1;
  int brokenBy = 255;
  int brokenTick = 0;

  bool get isBroken => brokenBy != 255;

  bool involves(int nation) => a == nation || b == nation;

  int other(int nation) => a == nation ? b : a;

  bool isActive(int tick) {
    if (isBroken) return false;
    if (expiryTick >= 0 && tick > expiryTick) return false;
    return true;
  }
}

class War {
  int id = 0;
  int attacker = 0;
  int defender = 0;
  int startTick = 0;
  int goal = 0;
  int goalProvince = -1;
  int endTick = -1;

  bool get isRunning => endTick < 0;

  bool involves(int nation) => attacker == nation || defender == nation;

  int other(int nation) => attacker == nation ? defender : attacker;
}

class Alliance {
  int id = 0;
  String nameArabic = '';
  String emblem = '';
  String leadTag = '';
  List<int> members = [];

  bool contains(int nation) => members.contains(nation);
}

class Organization {
  String id = '';
  String nameArabic = '';
  int kind = 0;
  String foundedNote = '';
  double tradeBonus = 0;
  int stabilityBonus = 0;
  bool canSanction = false;
  List<int> members = [];
  List<int> suspended = [];
  List<int> sanctioned = [];

  bool contains(int nation) => members.contains(nation);

  bool isSuspended(int nation) => suspended.contains(nation);
}

class Loan {
  int id = 0;
  int lender = 0;
  int borrower = 0;
  int principal = 0;
  int outstanding = 0;
  int ratePermille = 0;
  int termMonths = 0;
  int monthlyPayment = 0;
  int originatedTick = 0;
  int kind = 0;
  int missedPayments = 0;
  int conditionBreaches = 0;
  bool defaulted = false;
}

class Sanction {
  int imposer = 0;
  int target = 0;
  int sinceTick = 0;
}

class TradePact {
  int first = 0;
  int second = 0;
  int sinceTick = 0;
}

class PressItem {
  int nation = 0;
  int kind = 0;
  int heat = 0;
  int sinceTick = 0;
}

class Embassy {
  int owner = 0;
  int host = 0;
  int sinceTick = 0;
}

class MilitaryBase {
  int id = 0;
  int provinceId = 0;
  int owner = 0;
  int host = 0;
  int kind = 0;
  String name = '';
  int builtTick = 0;
  bool granted = false;
}

class Fleet {
  int id = 0;
  int nation = 0;
  int provinceId = 0;

  /// The sea zone the fleet is sailing in, or -1 when it is in port. A fleet at
  /// sea has no province; it puts in at a port to be a fleet in harbour again.
  int seaZone = -1;
  int ships = 0;
  int strength = 0;
  // FleetMission.patrol: the C# Fleet starts on patrol, and a fleet on no
  // mission would fight at the 0.6 penalty until the player set one
  int mission = 1;
  int moveTarget = -1;
  int moveProgress = 0;
}

class AirWing {
  int id = 0;
  int nation = 0;
  int provinceId = 0;
  int planes = 0;
  // AirMission.superiority: the C# AirWing starts on superiority, and a wing on
  // no mission lifts nobody until the player set one
  int mission = 1;
}

/// Everything that changes. The save file is this object serialized.
/// Port of WorldState.cs.
class WorldState {
  int tick = 0;
  bool paused = false;
  bool cheatsEnabled = false;
  int speed = 2;
  int difficultyLevel = 1;
  int rngState = 0;
  int seed = 0;

  List<NationState> nations = [];
  List<ProvinceState> provinces = [];
  List<Army> armies = [];
  List<Treaty> treaties = [];
  List<War> wars = [];
  List<Alliance> alliances = [];
  List<Organization> organizations = [];
  List<Loan> loans = [];
  List<General> generals = [];
  List<Sanction> sanctions = [];
  List<TradePact> tradePacts = [];
  List<PressItem> press = [];
  List<Embassy> embassies = [];
  List<MilitaryBase> bases = [];
  List<Fleet> fleets = [];
  List<AirWing> airWings = [];
  List<RecruitOrder> recruitOrders = [];

  int nextArmyId = 1;
  int nextTreatyId = 1;
  int nextGeneralId = 1;
  int nextLoanId = 1;
  int nextBaseId = 1;
  int nextFleetId = 1;
  int nextWingId = 1;

  int playerNation = 0;
  int selectedProvince = -1;
  List<int> selectedProvinces = [];
  int lastCheckpointTick = 0;
  List<int> supplyDistance = [];
  Int8List relations = Int8List(0);
  int pendingCard = 0;
  int pendingCardSince = 0;
  int lastCardTick = 0;

  final EventLog events = EventLog();
  final DecisionLog decisions = DecisionLog();

  NationState? nation(int id) => id < nations.length ? nations[id] : null;

  int relation(int a, int b) {
    if (a == b) return 100;
    final int index = a * nations.length + b;
    return index >= 0 && index < relations.length ? relations[index] : 0;
  }

  void setRelation(int a, int b, int value) {
    if (a == b) return;
    if (value > 100) value = 100;
    if (value < -100) value = -100;
    final int forward = a * nations.length + b;
    final int backward = b * nations.length + a;
    if (forward < 0 || forward >= relations.length) return;
    relations[forward] = value;
    relations[backward] = value;
  }

  void resizeRelations() {
    relations = Int8List(nations.length * nations.length);
  }

  Organization? organization(String id) {
    for (final Organization o in organizations) {
      if (o.id == id) return o;
    }
    return null;
  }

  List<Organization> organizationsOf(int nation) {
    final List<Organization> result = [];
    for (final Organization o in organizations) {
      if (o.contains(nation)) result.add(o);
    }
    return result;
  }

  bool isSanctioned(int nation) {
    for (final Organization o in organizations) {
      if (!o.canSanction) continue;
      if (o.sanctioned.contains(nation)) return true;
    }
    return false;
  }

  Alliance? allianceOf(int nation) {
    for (final Alliance a in alliances) {
      if (a.contains(nation)) return a;
    }
    return null;
  }

  List<int> subjectsOf(int nation) {
    final List<int> result = [];
    for (int i = 1; i < nations.length; i++) {
      final NationState subject = nations[i];
      if (subject.isDefeated) continue;
      if (subject.overlord == nation) result.add(subject.id);
    }
    return result;
  }

  void recalculateStateReligions() {
    const int slots = ReligionSlot.count;
    final List<int> totals = List<int>.filled(nations.length * slots, 0);
    for (final ProvinceState province in provinces) {
      final int n = province.owner;
      if (n <= 0 || n >= nations.length) continue;
      final int weight = province.population < 1 ? 1 : province.population;
      for (int slot = 0; slot < slots && slot < province.religion.length; slot++) {
        totals[n * slots + slot] += province.religion[slot] * weight;
      }
    }
    for (int n = 1; n < nations.length; n++) {
      int best = 0;
      int bestValue = -1;
      for (int slot = 0; slot < slots; slot++) {
        if (totals[n * slots + slot] > bestValue) {
          bestValue = totals[n * slots + slot];
          best = slot;
        }
      }
      nations[n].stateReligion = best;
    }
  }

  ProvinceState? province(int id) => id >= 0 && id < provinces.length ? provinces[id] : null;

  Army? armyById(int id) {
    for (final Army a in armies) {
      if (a.id == id) return a;
    }
    return null;
  }

  List<Army> armiesOf(int nation) => armies.where((Army a) => a.nation == nation).toList();

  List<Army> armiesIn(int provinceId) => armies.where((Army a) => a.provinceId == provinceId).toList();

  War? findWar(int a, int b) {
    for (int i = wars.length - 1; i >= 0; i--) {
      final War war = wars[i];
      if (!war.isRunning) continue;
      if ((war.attacker == a && war.defender == b) || (war.attacker == b && war.defender == a)) return war;
    }
    return null;
  }

  List<War> warsOf(int nation) =>
      wars.where((War w) => w.isRunning && w.involves(nation)).toList();

  Treaty? findTreaty(int kind, int a, int b) {
    for (final Treaty t in treaties) {
      if (t.kind != kind || t.isBroken) continue;
      if ((t.a == a && t.b == b) || (t.a == b && t.b == a)) return t;
    }
    return null;
  }

  int countProvincesOf(int nation) => provinces.where((ProvinceState p) => p.owner == nation).length;

  int countControlledBy(int nation) =>
      provinces.where((ProvinceState p) => p.controller == nation).length;

  int totalPopulationOf(int nation) {
    int total = 0;
    for (final ProvinceState p in provinces) {
      if (p.owner == nation) total += p.population;
    }
    return total;
  }
}
