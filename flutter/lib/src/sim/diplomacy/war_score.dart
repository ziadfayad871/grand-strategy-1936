// Port of src/GrandStrategy.Sim/Diplomacy/WarScore.cs.
import 'dart:math' as math;

import '../narrative/arabic_text.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import '../simulation.dart';
import 'peace_terms.dart';

class WarScore {
  static int forWar(Simulation simulation, War? war, int nation) {
    if (war == null) return 0;
    final int attacker = ofAttacker(simulation, war);
    return nation == war.attacker ? attacker : 100 - attacker;
  }

  static int ofAttacker(Simulation simulation, War? war) {
    if (war == null) return 0;
    final WorldState world = simulation.world;
    int defenderTotal = 0, held = 0, lost = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      final ProvinceState province = world.provinces[p];
      if (province.owner == war.defender) {
        defenderTotal++;
        if (province.controller == war.attacker) held++;
      } else if (province.owner == war.attacker && province.controller == war.defender) {
        lost++;
      }
    }
    if (defenderTotal < 1) defenderTotal = 1;
    int score = (held * 140) ~/ defenderTotal;
    if (score > 70) score = 70;
    final int capital = _capitalOf(world, war.defender);
    if (capital >= 0 && world.provinces[capital].controller == war.attacker) score += 15;
    score += math.min(15, _battlesWon(simulation, war));
    score -= math.min(30, lost * 10);
    if (score < 0) score = 0;
    if (score > 100) score = 100;
    return score;
  }

  static int held(Simulation simulation, War war) {
    final WorldState world = simulation.world;
    int held = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].owner == war.defender &&
          world.provinces[p].controller == war.attacker) {
        held++;
      }
    }
    return held;
  }

  static int land(WorldState world, int nation) {
    int total = 0;
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].owner == nation) total++;
    }
    return total;
  }

  static int _capitalOf(WorldState world, int nation) {
    for (int p = 0; p < world.provinces.length; p++) {
      if (world.provinces[p].isCapital && world.provinces[p].owner == nation) return p;
    }
    return -1;
  }

  static int _battlesWon(Simulation simulation, War war) {
    final WorldState world = simulation.world;
    final List<SimEvent> events = world.events.between(war.startTick, world.tick);
    int won = 0;
    for (int i = 0; i < events.length; i++) {
      if (events[i].type == EventType.battleFought && events[i].actor == war.attacker) won++;
    }
    return won;
  }

  static int demand(Simulation simulation, War? war, int term, int provinceId) {
    if (term == PeaceTerm.truce) return 0;
    if (term == PeaceTerm.white) return 20;
    if (term == PeaceTerm.tribute) return 35;
    if (war != null && war.goal == WarGoal.recover && war.goalProvince == provinceId) return 45;
    return 55;
  }

  static String goalArabic(int goal) {
    if (goal == WarGoal.recover) return 'استعادة محافظة';
    if (goal == WarGoal.tribute) return 'جزية';
    if (goal == WarGoal.puppet) return 'تغيير الحكومة';
    if (goal == WarGoal.punish) return 'تأديب';
    return 'احتلال أرض';
  }

  static String explainArabic(Simulation simulation, War war, int nation) {
    final WorldState world = simulation.world;
    final int held = WarScore.held(simulation, war);
    final int other = war.other(nation);
    final int land = WarScore.land(world, other);
    final int score = forWar(simulation, war, nation);
    String text = 'بتحتل ${ArabicText.digits(held)} من ${ArabicText.digits(land)} محافظة';
    final int capital = _capitalOf(world, other);
    if (capital >= 0 && world.provinces[capital].controller == nation) {
      text += ' · عاصمتهم في إيدك';
    }
    final int months = (world.tick - war.startTick) ~/ (24 * 30);
    text += months <= 0
        ? ' · الحرب بدأت الشهر ده'
        : ' · الحرب بقالها ${ArabicText.digits(months)} شهر';
    text += ' · النقاط ${ArabicText.digits(score)}';
    return text;
  }
}
