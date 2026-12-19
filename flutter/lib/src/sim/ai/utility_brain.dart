// Port of src/GrandStrategy.Sim/Ai/UtilityBrain.cs.
import 'dart:math' as math;

import '../commands.dart';
import '../diplomacy/espionage_system.dart';
import '../economy/buildings.dart';
import '../military/movement_system.dart';
import '../politics/faction_system.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import '../world/armament.dart';
import '../world/difficulty.dart';
import '../world/nuclear.dart';
import '../world/subject.dart';

class _Candidate {
  int action = ActionType.idle;
  int targetNation = 0;
  int targetProvince = -1;
  int armyId = -1;
  double score = 0;
  final List<ScoreContribution> factors = [];
}

class _RunContext {
  final List<double> total = List<double>.filled(256, 0);
  final List<int> controlled = List<int>.filled(256, 0);
  final Map<int, double> near = {};

  /// The provinces each nation holds, in map order. One pass over the world
  /// builds it, so a nation's own choices do not each have to walk the world.
  final Map<int, List<int>> held = <int, List<int>>{};
}

class UtilityBrain {
  static final List<double> phaseMs = List<double>.filled(4, 0);
  static int phaseCalls = 0;

  static void runAll(Simulation simulation) {
    final WorldState world = simulation.world;
    final _RunContext context = _RunContext();
    for (int a = 0; a < world.armies.length; a++) {
      final Army army = world.armies[a];
      context.total[army.nation] += army.strength;
    }
    for (int p = 0; p < world.provinces.length; p++) {
      final int holder = world.provinces[p].controller;
      if (holder != 0) {
        context.controlled[holder]++;
        (context.held[holder] ??= <int>[]).add(p);
      }
    }
    final Map<int, List<int>> borders = _buildBorders(simulation);
    for (int i = 1; i < world.nations.length; i++) {
      final NationState nation = world.nations[i];
      if (nation.isDefeated) continue;
      if (nation.id == world.playerNation) continue;
      if (nation.isHumanControlled && !nation.isAway) continue;
      _decide(simulation, nation, borders, context);
    }
  }

  static Map<int, List<int>> _buildBorders(Simulation simulation) {
    final WorldState world = simulation.world;
    final Map<int, List<int>> result = {};
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      final int owner = province.controller;
      if (owner == 0) continue;
      final int neighbourCount = simulation.map.neighborCount(p);
      bool border = false;
      for (int k = 0; k < neighbourCount; k++) {
        if (world.provinces[simulation.map.neighborAt(p, k)].controller != owner) {
          border = true;
          break;
        }
      }
      if (!border) continue;
      result.putIfAbsent(owner, () => []).add(p);
    }
    return result;
  }

  static void _decide(Simulation simulation, NationState nation, Map<int, List<int>> borders,
      _RunContext context) {
    final WorldState world = simulation.world;
    final List<_Candidate> candidates = [];

    final List<int> border = borders[nation.id] ?? [];
    final int sample = math.min(simulation.config.borderProvinceSample, border.length);
    final Set<int> considered = {};
    for (int s = 0; s < sample; s++) {
      final int index = sample == 0 ? 0 : s * border.length ~/ sample;
      final List<int> neighbours = simulation.map.neighbors(border[index]);
      for (int k = 0; k < neighbours.length; k++) {
        final int target = neighbours[k];
        if (world.provinces[target].controller == nation.id) continue;
        if (!considered.add(target)) continue;
        final _Candidate? attack = _scoreAttack(simulation, nation, target, context);
        if (attack != null) candidates.add(attack);
      }
    }

    candidates.add(_scoreRecruit(simulation, nation, context));
    candidates.add(_scoreFortify(simulation, nation, border));
    candidates.add(_scoreEquipment(simulation, nation));
    candidates.add(_scoreNuclear(simulation, nation));
    final _Candidate? peace = _scorePeace(simulation, nation, context);
    if (peace != null) candidates.add(peace);
    final _Candidate? alliance = _scoreAlliance(simulation, nation, border, context);
    if (alliance != null) candidates.add(alliance);
    final _Candidate? rebels = _scoreRebels(simulation, nation, border);
    if (rebels != null) candidates.add(rebels);
    final _Candidate? spy = _scoreSpy(simulation, nation, border, context);
    if (spy != null) candidates.add(spy);
    final _Candidate? build = _scoreBuild(simulation, nation, context);
    final _Candidate? declare = _scoreDeclareWar(simulation, nation, border, context);
    if (declare != null) candidates.add(declare);
    final _Candidate? march = _scoreMarch(simulation, nation, border);
    if (march != null) candidates.add(march);
    if (build != null) candidates.add(build);
    candidates.add(_scoreTax(simulation, nation));
    final _Candidate? relief = _scoreTaxRelief(nation);
    if (relief != null) candidates.add(relief);
    candidates.add(_Candidate()..action = ActionType.idle..score = 0.0..targetProvince = -1);

    _Candidate best = candidates[0];
    for (int i = 1; i < candidates.length; i++) {
      final _Candidate candidate = candidates[i];
      if (candidate.score > best.score + 1e-9) {
        best = candidate;
        continue;
      }
      if ((candidate.score - best.score).abs() <= 1e-9) {
        if (candidate.action < best.action) {
          best = candidate;
          continue;
        }
        if (candidate.action == best.action && candidate.targetProvince < best.targetProvince) {
          best = candidate;
        }
      }
    }

    final DecisionRecord record = DecisionRecord()
      ..tick = world.tick
      ..nation = nation.id
      ..action = best.action
      ..targetNation = best.targetNation
      ..targetProvince = best.targetProvince
      ..score = best.score
      ..weightAggression = nation.weights.aggression
      ..weightCaution = nation.weights.caution
      ..weightTrade = nation.weights.trade
      ..weightRevenge = nation.weights.revenge
      ..factors = List<ScoreContribution>.from(best.factors)
      ..chosen = true;
    record.alternatives = [
      for (final _Candidate c in candidates)
        ScoredAlternative(c.action, c.targetNation, c.targetProvince, c.score)
    ];
    world.decisions.add(record);

    _execute(simulation, nation, best, record);
    phaseCalls++;
  }

  // ------------------------------------------------------------------ scoring

  static _Candidate? _scoreAttack(
      Simulation simulation, NationState nation, int provinceId, _RunContext context) {
    final WorldState world = simulation.world;
    final ProvinceState province = world.provinces[provinceId];
    final int ownerId = province.controller;
    if (ownerId == 0 || ownerId == nation.id) return null;
    final NationState? owner = world.nation(ownerId);
    if (owner == null) return null;

    final double ourStrength = _strengthNearCached(simulation, nation.id, provinceId, context);
    final double theirStrength = _strengthNearCached(simulation, ownerId, provinceId, context) +
        province.population / 200.0 +
        province.fortification * 1.5;
    double forceBalance = (ourStrength - theirStrength) / math.max(1.0, theirStrength);
    if (forceBalance < -1) forceBalance = -1;
    if (forceBalance > 2) forceBalance = 2;
    final double wealth = math.min(3.0, province.wealth / 20.0);
    final double noAlly = owner.allies.isEmpty ? 1.0 : 0.0;
    const double borderPressure = 1.0;
    final double revenge = math.min(2.0, nation.grievances[ownerId] / 60.0);
    final double risk = 0.2 + province.fortification * 0.1 + (1.0 - province.supplyLevel / 100.0);
    final double coalitionRisk = _coalitionRisk(context.controlled[nation.id]);

    final double aggression = nation.weights.aggression;
    final double caution = nation.weights.caution;
    final double revengeWeight = nation.weights.revenge;

    final _Candidate candidate = _Candidate()
      ..action = ActionType.attackProvince
      ..targetNation = ownerId
      ..targetProvince = provinceId;
    double points = 0;
    points = _add(candidate, ScoreFactor.forceBalance, forceBalance, aggression * 6, points);
    points = _add(candidate, ScoreFactor.provinceWealth, wealth, aggression * 2, points);
    points = _add(candidate, ScoreFactor.noAlly, noAlly, aggression * 2, points);
    points = _add(candidate, ScoreFactor.borderPressure, borderPressure, aggression * 1, points);
    points = _add(candidate, ScoreFactor.revenge, revenge, revengeWeight * 5, points);
    points = _add(candidate, ScoreFactor.caution, risk, -caution * 4, points);
    points = _add(candidate, ScoreFactor.coalitionRisk, coalitionRisk, -caution * 3, points);
    points = _add(
        candidate, ScoreFactor.supplyRisk, 1.0 - province.supplyLevel / 100.0, -caution * 2, points);
    final double odds = context.total[nation.id] / math.max(1.0, context.total[ownerId]);
    if (odds < 1.0) {
      points = _add(candidate, ScoreFactor.caution, 1.0 - odds, -caution * 8, points);
    }
    candidate.score = points;
    return candidate;
  }

  static _Candidate _scoreRecruit(Simulation simulation, NationState nation, _RunContext context) {
    final WorldState world = simulation.world;
    final _Candidate candidate = _Candidate()..action = ActionType.recruitArmy;
    double points = 0;
    double need = nation.atWarWith.isNotEmpty ? 1.0 : 0.45;
    final int wanted = math.max(2, context.controlled[nation.id] ~/ 6);
    if (_countArmies(world, nation.id) >= wanted) need *= 0.2;
    final double affordability = math.min(2.0, nation.treasury / 60.0);
    final double manpower = math.min(1.0, nation.manpower / 40.0);
    points = _add(candidate, ScoreFactor.manpower, manpower, nation.weights.aggression * 4, points);
    points = _add(candidate, ScoreFactor.treasury, affordability, nation.weights.caution * 2, points);
    points = _add(candidate, ScoreFactor.warExhaustion, need, nation.weights.aggression * 3, points);
    points = _add(candidate, ScoreFactor.caution, 1.0 - manpower, -nation.weights.caution * 2, points);
    candidate.score = points - 1.0;
    return candidate;
  }

  static double totalStrength(WorldState world, int nation) {
    double total = 0;
    for (int i = 0; i < world.armies.length; i++) {
      if (world.armies[i].nation == nation) total += world.armies[i].strength;
    }
    return total;
  }

  static int _countArmies(WorldState world, int nation) {
    int count = 0;
    for (int i = 0; i < world.armies.length; i++) {
      if (world.armies[i].nation == nation) count++;
    }
    return count;
  }

  static double equipmentScore(Simulation simulation, NationState nation) =>
      _scoreEquipment(simulation, nation).score;

  static double nuclearScore(Simulation simulation, NationState nation) =>
      _scoreNuclear(simulation, nation).score;

  static _Candidate _scoreEquipment(Simulation simulation, NationState nation) {
    final WorldState world = simulation.world;
    if (!Armament.hasMilitaryIndustry(world, nation.id)) {
      return _Candidate()..action = ActionType.buyEquipment..score = -50;
    }
    final Army? army = _strongestArmy(simulation, nation.id);
    if (army == null) return _Candidate()..action = ActionType.buyEquipment..score = -50;
    if (army.tanks >= Armament.maxTanks && army.planes >= Armament.maxPlanes) {
      return _Candidate()..action = ActionType.buyEquipment..score = -50;
    }
    if (nation.treasury < Armament.tankCost + 80) {
      return _Candidate()..action = ActionType.buyEquipment..score = -50;
    }
    final _Candidate candidate = _Candidate()
      ..action = ActionType.buyEquipment
      ..targetProvince = army.provinceId;
    double points = 0;
    final double atWar = nation.atWarWith.isNotEmpty ? 1.0 : 0.4;
    final double affordable = math.min(1.5, nation.treasury / Armament.planeCost);
    points = _add(candidate, ScoreFactor.manpower, atWar, nation.weights.aggression * 3, points);
    points = _add(candidate, ScoreFactor.treasury, affordable, nation.weights.caution * 2, points);
    candidate.score = points + 4.0;
    return candidate;
  }

  static _Candidate _scoreNuclear(Simulation simulation, NationState nation) {
    final WorldState world = simulation.world;
    final (bool ok, String _) = Nuclear.prerequisiteMet(world, nation);
    if (!ok) return _Candidate()..action = ActionType.fundNuclear..score = -50;
    if (nation.treasury < Nuclear.fundCost * 12) {
      return _Candidate()..action = ActionType.fundNuclear..score = -50;
    }
    final _Candidate candidate = _Candidate()
      ..action = ActionType.fundNuclear
      ..targetProvince = nation.capitalProvince;
    double points = 0;
    points = _add(candidate, ScoreFactor.treasury, math.min(2.0, nation.treasury / 400.0),
        nation.weights.aggression * 2, points);
    candidate.score = points + 1.0;
    return candidate;
  }

  static _Candidate _scoreFortify(
      Simulation simulation, NationState nation, List<int> border) {
    final WorldState world = simulation.world;
    int target = nation.capitalProvince;
    if (border.isNotEmpty) target = border[0];
    if (target < 0 || target >= world.provinces.length) {
      return _Candidate()..action = ActionType.buildFortification..score = -50;
    }
    final ProvinceState province = world.provinces[target];
    final _Candidate candidate = _Candidate()
      ..action = ActionType.buildFortification
      ..targetProvince = target;
    double points = 0;
    points = _add(candidate, ScoreFactor.fortification, province.fortification.toDouble(),
        -nation.weights.caution * 2, points);
    points = _add(candidate, ScoreFactor.treasury, math.min(2.0, nation.treasury / 60.0),
        nation.weights.caution * 2, points);
    candidate.score = points - 2.0;
    return candidate;
  }

  static int _costOf(int kind) {
    final BuildingSpec? spec = Buildings.of(kind);
    return spec != null ? spec.cost : 999;
  }

  static _Candidate? _scoreBuild(
      Simulation simulation, NationState nation, _RunContext context) {
    final WorldState world = simulation.world;
    int target = -1;
    int bestPopulation = 0;
    final List<int> held = context.held[nation.id] ?? const <int>[];
    for (int i = 0; i < held.length; i++) {
      final int p = held[i];
      final ProvinceState province = world.provinces[p];
      if (province.controller != nation.id) continue;
      if (province.building != 0 || province.buildProgress > 0) continue;
      if (province.population < 150) continue;
      if (province.population <= bestPopulation) continue;
      bestPopulation = province.population;
      target = p;
    }
    if (target < 0) return null;
    final int cost = nation.treasury >= 130
        ? _costOf(BuildingKind.civilianFactory)
        : _costOf(BuildingKind.farm);
    if (nation.treasury < cost + 60) return null;
    final _Candidate candidate = _Candidate()
      ..action = ActionType.buildBuilding
      ..targetProvince = target;
    double points = 0;
    points = _add(candidate, ScoreFactor.treasury, math.min(2.0, nation.treasury / 300.0),
        nation.weights.trade * 8, points);
    points = _add(candidate, ScoreFactor.aggression, 1.0, -nation.weights.aggression * 2, points);
    final bool atWar = nation.atWarWith.isNotEmpty;
    candidate.score = (points + 2.5) * (atWar ? 0.35 : 1.0);
    return candidate;
  }

  static _Candidate? _scoreDeclareWar(
      Simulation simulation, NationState nation, List<int> border, _RunContext context) {
    final WorldState world = simulation.world;
    if (border.isEmpty) return null;
    if (nation.atWarWith.length >= 2) return null;
    if (nation.overlord != Subjects.noOverlord) return null;
    int target = 0;
    double bestRatio = 0;
    for (int b = 0; b < border.length; b++) {
      final List<int> neighbours = simulation.map.neighbors(border[b]);
      for (int k = 0; k < neighbours.length; k++) {
        final ProvinceState province = world.provinces[neighbours[k]];
        final int owner = province.controller != 0 ? province.controller : province.owner;
        if (owner == 0 || owner == nation.id) continue;
        if (nation.isAtWarWith(owner)) continue;
        if (nation.isAlliedWith(owner)) continue;
        final Alliance? bloc = world.allianceOf(nation.id);
        if (bloc != null && bloc.contains(owner)) continue;
        final double ratio =
            context.controlled[nation.id] / math.max(1, context.controlled[owner]);
        if (ratio < 1.2) continue;
        if (ratio <= bestRatio) continue;
        bestRatio = ratio;
        target = owner;
      }
    }
    if (target == 0) return null;
    final _Candidate candidate = _Candidate()
      ..action = ActionType.declareWar
      ..targetNation = target;
    double points = 0;
    points = _add(candidate, ScoreFactor.aggression, math.min(2.0, bestRatio - 1.0),
        nation.weights.aggression * 7, points);
    points = _add(candidate, ScoreFactor.warExhaustion, nation.warExhaustion / 100.0,
        -nation.weights.caution * 8, points);
    candidate.score = points - 2.5;
    return candidate;
  }

  static bool _canStrikeFrom(Simulation simulation, NationState nation, int provinceId) {
    if (provinceId < 0) return false;
    final List<int> neighbours = simulation.map.neighbors(provinceId);
    for (int k = 0; k < neighbours.length; k++) {
      final int held = simulation.world.provinces[neighbours[k]].controller;
      if (held == 0 || held == nation.id) continue;
      if (nation.isAtWarWith(held)) return true;
    }
    return false;
  }

  static _Candidate? _scoreMarch(Simulation simulation, NationState nation, List<int> border) {
    final WorldState world = simulation.world;
    if (nation.atWarWith.isEmpty) return null;
    if (border.isEmpty) return null;

    int front = -1;
    for (int b = 0; b < border.length && front < 0; b++) {
      final List<int> neighbours = simulation.map.neighbors(border[b]);
      for (int k = 0; k < neighbours.length; k++) {
        final int held = world.provinces[neighbours[k]].controller;
        if (held == 0 || held == nation.id) continue;
        if (!nation.isAtWarWith(held)) continue;
        front = border[b];
        break;
      }
    }
    if (front < 0) return null;

    Army? strongest;
    for (int i = 0; i < world.armies.length; i++) {
      final Army army = world.armies[i];
      if (army.nation != nation.id || army.strength <= 0) continue;
      if (_canStrikeFrom(simulation, nation, army.provinceId)) continue;
      if (strongest == null || army.strength > strongest.strength) strongest = army;
    }
    if (strongest == null) return null;
    if (strongest.provinceId == front) return null;
    final _Candidate candidate = _Candidate()
      ..action = ActionType.moveArmy
      ..targetProvince = front;
    double points = 0;
    points = _add(candidate, ScoreFactor.aggression, 1.0, nation.weights.aggression * 6, points);
    points = _add(candidate, ScoreFactor.warExhaustion, nation.warExhaustion / 100.0,
        -nation.weights.caution * 4, points);
    candidate.score = points + 2.0;
    candidate.armyId = strongest.id;
    return candidate;
  }

  static _Candidate? _scorePeace(
      Simulation simulation, NationState nation, _RunContext context) {
    if (nation.atWarWith.isEmpty) return null;
    final int enemy = nation.atWarWith[0];
    final _Candidate candidate = _Candidate()
      ..action = ActionType.offerPeace
      ..targetNation = enemy;
    double points = 0;
    points = _add(candidate, ScoreFactor.warExhaustion, nation.warExhaustion / 100.0,
        nation.weights.caution * 8, points);
    final double ratio = context.controlled[nation.id] / math.max(1, context.controlled[enemy]);
    final double losing = ratio < 1 ? 1.0 - ratio : 0.0;
    points = _add(
        candidate, ScoreFactor.enemyWeakness, losing, nation.weights.caution * 6, points);
    points = _add(candidate, ScoreFactor.aggression, 1.0, -nation.weights.aggression * 6, points);
    final bool spent = nation.warExhaustion >= 30;
    final bool losingGround = ratio < 0.6;
    if (!spent && !losingGround) return null;
    if (nation.warExhaustion >= 30) points += 5.0;
    if (nation.warExhaustion >= 50) points += 5.0;
    if (ratio < 0.6) points += 4.0;
    if (ratio < 0.3) points += 4.0;
    candidate.score = points;
    return candidate;
  }

  static _Candidate? _scoreAlliance(
      Simulation simulation, NationState nation, List<int> border, _RunContext context) {
    final WorldState world = simulation.world;
    if (border.isEmpty) return null;
    final int provinceId = border[0];
    final int neighbour = world.provinces[provinceId].controller;
    if (neighbour == 0 || neighbour == nation.id) return null;
    if (nation.isAtWarWith(neighbour) || nation.isAlliedWith(neighbour)) return null;
    if (nation.allies.length >= 3) return null;
    final _Candidate candidate = _Candidate()
      ..action = ActionType.proposeAlliance
      ..targetNation = neighbour
      ..targetProvince = provinceId;
    double points = 0;
    final double weakness =
        math.min(1.5, 1.0 / math.max(0.5, context.controlled[nation.id] / 8.0));
    points = _add(candidate, ScoreFactor.allySupport, weakness, nation.weights.caution * 5, points);
    points = _add(candidate, ScoreFactor.reputation, world.nation(neighbour)!.reputationScore(),
        nation.weights.trade * 3, points);
    points = _add(candidate, ScoreFactor.aggression, 1.0, -nation.weights.aggression * 3, points);
    candidate.score = points - 4.0;
    return candidate;
  }

  static _Candidate? _scoreRebels(Simulation simulation, NationState nation, List<int> border) {
    final WorldState world = simulation.world;
    if (border.isEmpty || nation.treasury < 60) return null;
    final int provinceId = border[0];
    final int owner = world.provinces[provinceId].controller;
    if (owner == 0 || owner == nation.id) return null;
    final _Candidate candidate = _Candidate()
      ..action = ActionType.fundRebels
      ..targetNation = owner
      ..targetProvince = provinceId;
    double points = 0;
    points = _add(candidate, ScoreFactor.provinceWealth,
        math.min(2.0, world.provinces[provinceId].wealth / 20.0), nation.weights.aggression * 2,
        points);
    points = _add(candidate, ScoreFactor.caution, 1.0, -nation.weights.caution * 5, points);
    points = _add(candidate, ScoreFactor.revenge, math.min(2.0, nation.grievances[owner] / 60.0),
        nation.weights.revenge * 4, points);
    candidate.score = points - 6.0;
    return candidate;
  }

  static _Candidate? _scoreSpy(
      Simulation simulation, NationState nation, List<int> border, _RunContext context) {
    final WorldState world = simulation.world;
    if (border.isEmpty || nation.treasury < 40) return null;
    final int provinceId = border[0];
    final int owner = world.provinces[provinceId].controller;
    if (owner == 0 || owner == nation.id) return null;
    final _Candidate candidate = _Candidate()
      ..action = ActionType.runSpyMission
      ..targetNation = owner
      ..targetProvince = provinceId;
    double points = 0;
    points = _add(candidate, ScoreFactor.caution, 1.0, -nation.weights.caution * 4, points);
    points = _add(
        candidate,
        ScoreFactor.enemyWeakness,
        math.min(1.5, 1.0 / math.max(0.5, context.controlled[owner] / 8.0)),
        nation.weights.aggression * 3,
        points);
    candidate.score = points - 7.0;
    return candidate;
  }

  static _Candidate _scoreTax(Simulation simulation, NationState nation) {
    final _Candidate candidate = _Candidate()..action = ActionType.raiseTaxes;
    double points = 0;
    final double room = (100 - nation.taxRate) / 100.0;
    final double strain = nation.stability < 50 ? 1.0 : 0.0;
    points = _add(candidate, ScoreFactor.treasury, room, nation.weights.trade * 3, points);
    points = _add(candidate, ScoreFactor.caution, strain, -nation.weights.caution * 4, points);
    candidate.score = points - 9.0;
    return candidate;
  }

  static _Candidate? _scoreTaxRelief(NationState nation) {
    final int workers = nation.factionMood[Faction.workers];
    if (nation.taxRate <= 30 ||
        nation.treasury < 75 ||
        workers >= 45 ||
        nation.stability >= 55) {
      return null;
    }
    final _Candidate candidate = _Candidate()..action = ActionType.lowerTaxes;
    double points = 0;
    points = _add(candidate, ScoreFactor.workerDiscontent, (45 - workers) / 45.0,
        8 + nation.weights.caution * 14, points);
    points = _add(candidate, ScoreFactor.caution, (55 - nation.stability) / 55.0,
        6 + nation.weights.caution * 14, points);
    points = _add(candidate, ScoreFactor.treasury, math.min(1.0, nation.treasury / 300.0),
        4 + nation.weights.trade * 4, points);
    candidate.score = points - 7;
    return candidate;
  }

  static double _add(
      _Candidate candidate, int factor, double raw, double weight, double points) {
    final double contribution = raw * weight;
    candidate.factors.add(ScoreContribution(factor, raw, weight, contribution));
    return points + contribution;
  }

  static double _strengthNearCached(
      Simulation simulation, int nation, int provinceId, _RunContext context) {
    final int key = (nation << 16) | provinceId;
    final double? cached = context.near[key];
    if (cached != null) return cached;
    final double value = _strengthNear(simulation, nation, provinceId);
    context.near[key] = value;
    return value;
  }

  static double _strengthNear(Simulation simulation, int nation, int provinceId) {
    final WorldState world = simulation.world;
    double total = 0;
    for (int i = 0; i < world.armies.length; i++) {
      final Army army = world.armies[i];
      if (army.nation != nation) continue;
      if (army.provinceId == provinceId) {
        total += army.strength;
      } else if (simulation.map.areAdjacent(army.provinceId, provinceId)) {
        total += army.strength * 0.6;
      } else {
        total += army.strength * 0.15;
      }
    }
    return total;
  }

  static double _coalitionRisk(int provincesHeld) {
    return math.min(1.0, math.max(0.0, (provincesHeld - 25) / 60.0));
  }

  // ------------------------------------------------------------------ execution

  static void _execute(
      Simulation simulation, NationState nation, _Candidate choice, DecisionRecord record) {
    final WorldState world = simulation.world;
    final int tick = world.tick;
    switch (choice.action) {
      case ActionType.attackProvince:
        final int target = world.provinces[choice.targetProvince].controller;
        if (target == 0 || target == nation.id) return;
        final double warBar = simulation.config.aggressionWarThreshold *
            (nation.id == world.playerNation ? 1.0 : Difficulty.aiAggression(world.difficultyLevel));
        if (!nation.isAtWarWith(target) && choice.score >= warBar) {
          simulation.apply(
              SimCommand(CommandType.declareWar, nation.id, tick, targetNation: target));
        }
        if (!nation.isAtWarWith(target)) return;
        if (_countArmies(world, nation.id) <= 1) return;
        final Army? army = _strongestArmy(simulation, nation.id);
        if (army == null) return;
        int hop = army.provinceId == choice.targetProvince
            ? choice.targetProvince
            : MovementSystem.nextHopToward(
                simulation, nation.id, army.provinceId, choice.targetProvince, 600);
        if (hop < 0) {
          final int staging =
              _borderProvinceToward(simulation, nation.id, choice.targetProvince);
          if (staging >= 0) {
            hop = army.provinceId == staging
                ? choice.targetProvince
                : MovementSystem.nextHopToward(
                    simulation, nation.id, army.provinceId, staging, 600);
          }
        }
        if (hop >= 0) {
          simulation.apply(SimCommand(CommandType.moveArmy, nation.id, tick,
              targetNation: 0, provinceId: hop, armyId: army.id));
        }
        return;
      case ActionType.recruitArmy:
        if (nation.treasury < 20 || nation.manpower < 2) return;
        simulation.apply(SimCommand(CommandType.recruitArmy, nation.id, tick,
            targetNation: 0,
            provinceId: nation.capitalProvince,
            armyId: -1,
            amount: simulation.config.startingArmyStrength));
        return;
      case ActionType.moveArmy:
        if (choice.armyId < 0 || choice.targetProvince < 0) return;
        simulation.apply(SimCommand(CommandType.moveArmy, nation.id, tick,
            targetNation: 0, provinceId: choice.targetProvince, armyId: choice.armyId));
        return;
      case ActionType.declareWar:
        if (choice.targetNation == 0) return;
        simulation.apply(SimCommand(CommandType.declareWar, nation.id, tick,
            targetNation: choice.targetNation,
            provinceId: -1,
            armyId: -1,
            amount: 0,
            textId: WarGoal.conquest));
        return;
      case ActionType.buildBuilding:
        final int cost = nation.treasury >= 130
            ? _costOf(BuildingKind.civilianFactory)
            : _costOf(BuildingKind.farm);
        if (nation.treasury < cost) return;
        final int kind =
            nation.treasury >= 130 ? BuildingKind.civilianFactory : BuildingKind.farm;
        simulation.apply(SimCommand(CommandType.buildBuilding, nation.id, tick,
            targetNation: 0, provinceId: choice.targetProvince, armyId: -1, amount: kind));
        return;
      case ActionType.buildFortification:
        if (nation.treasury < 30) return;
        simulation.apply(SimCommand(CommandType.buildFortification, nation.id, tick,
            targetNation: 0, provinceId: choice.targetProvince));
        return;
      case ActionType.offerPeace:
        simulation.apply(SimCommand(CommandType.offerPeace, nation.id, tick,
            targetNation: choice.targetNation));
        return;
      case ActionType.proposeAlliance:
        simulation.apply(SimCommand(CommandType.proposeAlliance, nation.id, tick,
            targetNation: choice.targetNation));
        return;
      case ActionType.fundRebels:
        if (nation.treasury < 25) return;
        simulation.apply(SimCommand(CommandType.fundRebels, nation.id, tick,
            targetNation: 0, provinceId: choice.targetProvince));
        return;
      case ActionType.runSpyMission:
        if (nation.treasury < 15) return;
        simulation.apply(SimCommand(CommandType.runSpyMission, nation.id, tick,
            targetNation: 0,
            provinceId: choice.targetProvince,
            armyId: -1,
            amount: 0,
            textId: SpyMission.scout));
        return;
      case ActionType.buyEquipment:
        final Army? army = _strongestArmy(simulation, nation.id);
        if (army == null) return;
        final bool plane = nation.treasury >= Armament.planeCost + 60 &&
            army.planes < Armament.maxPlanes;
        final int kind = plane ? CommandType.buyPlanes : CommandType.buyTanks;
        simulation.apply(SimCommand(kind, nation.id, tick,
            targetNation: 0, provinceId: -1, armyId: army.id));
        return;
      case ActionType.fundNuclear:
        simulation.apply(SimCommand(CommandType.fundNuclearProgramme, nation.id, tick));
        return;
      case ActionType.raiseTaxes:
      case ActionType.lowerTaxes:
        final int next = math.max(
            0,
            math.min(
                100,
                nation.taxRate +
                    (choice.action == ActionType.raiseTaxes ? 5 : -5)));
        if (next != nation.taxRate) {
          simulation.apply(SimCommand(CommandType.setTaxRate, nation.id, tick,
              targetNation: 0, provinceId: -1, armyId: -1, amount: next));
        }
        return;
      default:
        return;
    }
  }

  static int _borderProvinceToward(Simulation simulation, int nation, int targetProvince) {
    final WorldState world = simulation.world;
    if (targetProvince < 0 || targetProvince >= world.provinces.length) return -1;
    int best = -1;
    final List<int> neighbours = simulation.map.neighbors(targetProvince);
    for (int i = 0; i < neighbours.length; i++) {
      final int candidate = neighbours[i];
      final ProvinceState province = world.provinces[candidate];
      if (province.controller != nation) continue;
      if (world.armiesIn(candidate).isNotEmpty) return candidate;
      if (best < 0) best = candidate;
    }
    return best;
  }

  static Army? _strongestArmy(Simulation simulation, int nation) {
    final WorldState world = simulation.world;
    Army? best;
    for (int i = 0; i < world.armies.length; i++) {
      final Army army = world.armies[i];
      if (army.nation != nation) continue;
      if (best == null || army.strength > best.strength) best = army;
    }
    return best;
  }
}
