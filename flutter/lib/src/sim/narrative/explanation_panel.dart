// Port of src/GrandStrategy.Sim/Narrative/ExplanationPanel.cs.
import 'dart:math' as math;

import '../../core/game_time.dart';
import '../sim_events.dart';
import '../sim_model.dart';
import 'arabic_text.dart';

class ExplainedFactor {
  String label = '';
  String labelArabic = '';
  double rawValue = 0;
  double weight = 0;
  double points = 0;
  String pointsText = '';
}

class ExplainedAlternative {
  String label = '';
  String labelArabic = '';
  double score = 0;
  bool chosen = false;
  String scoreText = '';
}

class Explanation {
  String nationName = '';
  String nationNameArabic = '';
  String targetName = '';
  String targetNameArabic = '';
  String actionLabel = '';
  String actionLabelArabic = '';
  String dateText = '';
  String summary = '';
  String summaryArabic = '';
  String scoreText = '';
  double weightAggression = 0;
  double weightCaution = 0;
  double weightTrade = 0;
  double weightRevenge = 0;
  List<ExplainedFactor> factors = [];
  List<ExplainedAlternative> alternatives = [];
  List<String> counterfactuals = [];
  List<String> counterfactualsArabic = [];
  int decisionId = 0;
}

class ExplanationPanel {
  static Explanation? explain(WorldState world, int nation, int target, int action) {
    DecisionRecord? record = world.decisions.latestAgainst(nation, target, action);
    record ??= world.decisions.latestFor(nation);
    if (record == null) return null;

    final NationState? actor = world.nation(record.nation);
    final NationState? other = world.nation(record.targetNation);
    final Explanation explanation = Explanation()
      ..decisionId = record.id
      ..nationName = actor != null ? _displayName(actor) : ''
      ..nationNameArabic = actor != null ? _displayNameArabic(actor) : ''
      ..targetName = other != null ? _displayName(other) : ''
      ..targetNameArabic = other != null ? _displayNameArabic(other) : ''
      ..actionLabel = actionLabel(record.action)
      ..actionLabelArabic = actionLabelArabic(record.action)
      ..dateText = _dateEnglish(record.tick)
      ..scoreText = _signedEnglish(record.score)
      ..weightAggression = record.weightAggression
      ..weightCaution = record.weightCaution
      ..weightTrade = record.weightTrade
      ..weightRevenge = record.weightRevenge;

    final List<ScoreContribution> sorted = List<ScoreContribution>.from(record.factors);
    sorted.sort((ScoreContribution a, ScoreContribution b) =>
        b.points.abs().compareTo(a.points.abs()));
    for (int i = 0; i < sorted.length; i++) {
      explanation.factors.add(ExplainedFactor()
        ..label = factorLabel(sorted[i].factor)
        ..labelArabic = factorLabelArabic(sorted[i].factor)
        ..rawValue = sorted[i].rawValue
        ..weight = sorted[i].weight
        ..points = sorted[i].points
        ..pointsText = ArabicText.signed(sorted[i].points));
    }

    for (int i = 0; i < record.alternatives.length; i++) {
      final ScoredAlternative alternative = record.alternatives[i];
      explanation.alternatives.add(ExplainedAlternative()
        ..label = actionLabel(alternative.action)
        ..labelArabic = actionLabelArabic(alternative.action)
        ..score = alternative.score
        ..chosen = alternative.action == record.action &&
            alternative.targetProvince == record.targetProvince
        ..scoreText = ArabicText.signed(alternative.score));
    }
    explanation.alternatives
        .sort((ExplainedAlternative a, ExplainedAlternative b) => b.score.compareTo(a.score));

    explanation.summary = _buildSummary(explanation, record);
    explanation.summaryArabic = _buildSummaryArabic(explanation, record);
    explanation.counterfactuals = _buildCounterfactuals(explanation, record);
    explanation.counterfactualsArabic = _buildCounterfactualsArabic(explanation, record);
    return explanation;
  }

  static String _displayName(NationState nation) =>
      nation.name.isEmpty ? nation.nameArabic : nation.name;

  static const List<String> _monthsEnglish = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  static String _dateEnglish(int tick) {
    final GameDate date = GameTime.dateAt(tick);
    final int index = date.month - 1;
    final String month = index >= 0 && index < _monthsEnglish.length ? _monthsEnglish[index] : '';
    return '${date.day} $month ${date.year}';
  }

  static String _signedEnglish(double value) {
    final int rounded = _roundHalfEven(value);
    return '${rounded >= 0 ? '+' : '-'}${rounded.abs()}';
  }

  static String _buildSummary(Explanation explanation, DecisionRecord record) {
    if (explanation.factors.isEmpty) return '';
    final ExplainedFactor first = explanation.factors[0];
    String text = '${explanation.nationName} decided to ${explanation.actionLabel}';
    if (explanation.targetName.isNotEmpty) text += ' ${explanation.targetName}';
    text += ' because ${first.label} gave ${first.pointsText}';
    int positive = 0;
    for (int i = 0; i < explanation.factors.length; i++) {
      if (explanation.factors[i].points <= 0) continue;
      if (positive == 0) {
        positive++;
        continue;
      }
      text +=
          ', and ${explanation.factors[i].label} ${explanation.factors[i].pointsText}';
      positive++;
      if (positive >= 3) break;
    }
    return '$text. Total ${explanation.scoreText} on ${explanation.dateText}.';
  }

  static List<String> _buildCounterfactuals(Explanation explanation, DecisionRecord record) {
    final List<String> result = [];
    for (int i = 0; i < explanation.factors.length && result.length < 3; i++) {
      final ExplainedFactor factor = explanation.factors[i];
      if (factor.points.abs() < 3) continue;
      final double swing = factor.points * 0.5;
      final double changed = record.score - swing;
      result.add(
          'If ${factor.label}${factor.points > 0 ? ' had been halved' : ' had risen'}, the score would have been ${_signedEnglish(changed)} instead of ${_signedEnglish(record.score)}.');
    }
    if (result.isEmpty) {
      result.add(
          'No single factor was enough to change the decision: the gap between the best alternative and the chosen score ${ArabicText.signed(record.score - _highestAlternative(record))}.');
    }
    return result;
  }

  static const List<String> _monthsArabic = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
  ];

  static String _dateArabic(int tick) {
    final GameDate date = GameTime.dateAt(tick);
    final int index = date.month - 1;
    final String month = index >= 0 && index < _monthsArabic.length ? _monthsArabic[index] : '';
    return '${date.day} $month ${date.year}';
  }

  static String _displayNameArabic(NationState nation) =>
      nation.nameArabic.isEmpty ? nation.name : nation.nameArabic;

  static String _buildSummaryArabic(Explanation explanation, DecisionRecord record) {
    if (explanation.factors.isEmpty) return '';
    String text = '${explanation.nationNameArabic}: ${explanation.actionLabelArabic}';
    if (explanation.targetNameArabic.isNotEmpty) {
      text += ' ${explanation.targetNameArabic}';
    }
    text +=
        '. العوامل اللي رجّحت القرار: ${explanation.factors[0].labelArabic} ${explanation.factors[0].pointsText}';
    int positive = 0;
    for (int i = 0; i < explanation.factors.length; i++) {
      if (explanation.factors[i].points <= 0) continue;
      if (positive == 0) {
        positive++;
        continue;
      }
      text += '، ${explanation.factors[i].labelArabic} ${explanation.factors[i].pointsText}';
      positive++;
      if (positive >= 3) break;
    }
    return '$text. المجموع ${explanation.scoreText} في ${_dateArabic(record.tick)}.';
  }

  static List<String> _buildCounterfactualsArabic(Explanation explanation, DecisionRecord record) {
    final List<String> result = [];
    for (int i = 0; i < explanation.factors.length && result.length < 3; i++) {
      final ExplainedFactor factor = explanation.factors[i];
      if (factor.points.abs() < 3) continue;
      final double swing = factor.points * 0.5;
      final double changed = record.score - swing;
      result.add(factor.points > 0
          ? 'لو نقاط «${factor.labelArabic}» اتقلّت للنص: ${_signedEnglish(changed)} بدل ${_signedEnglish(record.score)}.'
          : 'لو نقاط «${factor.labelArabic}» زادت: ${_signedEnglish(changed)} بدل ${_signedEnglish(record.score)}.');
    }
    if (result.isEmpty) {
      result.add(
          'مفيش عامل واحد كان كفاية يغيّر القرار: الفرق بين أحسن بديل والقرار اللي اتاخد ${ArabicText.signed(record.score - _highestAlternative(record))}.');
    }
    return result;
  }

  static String actionLabelArabic(int action) {
    switch (action) {
      case ActionType.attackProvince:
        return 'يهجم على';
      case ActionType.moveArmy:
        return 'يحرّك جيش ناحية';
      case ActionType.recruitArmy:
        return 'يجنّد جيش';
      case ActionType.buildFortification:
        return 'يبني تحصينات في';
      case ActionType.offerPeace:
        return 'يطلب السلام من';
      case ActionType.proposeAlliance:
        return 'يعرض تحالف على';
      case ActionType.fundRebels:
        return 'يموّل متمردين في';
      case ActionType.runSpyMission:
        return 'يبعت جاسوس إلى';
      case ActionType.raiseTaxes:
        return 'يرفع الضرايب';
      case ActionType.lowerTaxes:
        return 'يقلل الضرايب';
      case ActionType.mergeArmies:
        return 'يضم الجيوش';
      default:
        return 'يستنى';
    }
  }

  static String factorLabelArabic(int factor) {
    switch (factor) {
      case ScoreFactor.forceBalance:
        return 'التفوق العسكري';
      case ScoreFactor.provinceWealth:
        return 'ثروة الولايات';
      case ScoreFactor.noAlly:
        return 'مفيش حلفاء للعدو';
      case ScoreFactor.borderPressure:
        return 'ضغط الحدود';
      case ScoreFactor.revenge:
        return 'الانتقام';
      case ScoreFactor.tradeValue:
        return 'قيمة التجارة';
      case ScoreFactor.workerDiscontent:
        return 'غضب العمال';
      case ScoreFactor.caution:
        return 'الحذر';
      case ScoreFactor.supplyRisk:
        return 'خطر الإمداد';
      case ScoreFactor.coalitionRisk:
        return 'خطر التحالفات';
      case ScoreFactor.warExhaustion:
        return 'إجهاد الحرب';
      case ScoreFactor.enemyWeakness:
        return 'ضعف العدو';
      case ScoreFactor.distance:
        return 'المسافة';
      case ScoreFactor.fortification:
        return 'التحصينات';
      case ScoreFactor.reputation:
        return 'السمعة';
      case ScoreFactor.treasury:
        return 'الخزانة';
      case ScoreFactor.manpower:
        return 'القوى البشرية';
      case ScoreFactor.allySupport:
        return 'دعم الحلفاء';
      case ScoreFactor.betrayalMemory:
        return 'ذاكرة الخيانة';
      case ScoreFactor.goalAlignment:
        return 'الهدف الوطني';
      case ScoreFactor.aggression:
        return 'العدوانية';
      default:
        return 'عامل تاني';
    }
  }

  static double _highestAlternative(DecisionRecord record) {
    double best = -1.7976931348623157e308;
    for (int i = 0; i < record.alternatives.length; i++) {
      final ScoredAlternative alternative = record.alternatives[i];
      if (alternative.action == record.action &&
          alternative.targetProvince == record.targetProvince) {
        continue;
      }
      if (alternative.score > best) best = alternative.score;
    }
    return best == -1.7976931348623157e308 ? record.score : best;
  }

  static String actionLabel(int action) {
    switch (action) {
      case ActionType.attackProvince:
        return 'attack';
      case ActionType.moveArmy:
        return 'move an army toward';
      case ActionType.recruitArmy:
        return 'recruit an army';
      case ActionType.buildFortification:
        return 'build fortifications in';
      case ActionType.offerPeace:
        return 'ask for peace from';
      case ActionType.proposeAlliance:
        return 'offer an alliance to';
      case ActionType.fundRebels:
        return 'fund rebels in';
      case ActionType.runSpyMission:
        return 'send a spy to';
      case ActionType.raiseTaxes:
        return 'raise taxes';
      case ActionType.lowerTaxes:
        return 'lower taxes';
      case ActionType.mergeArmies:
        return 'merge armies';
      default:
        return 'wait';
    }
  }

  static String factorLabel(int factor) {
    switch (factor) {
      case ScoreFactor.forceBalance:
        return 'Military superiority';
      case ScoreFactor.provinceWealth:
        return 'Province wealth';
      case ScoreFactor.noAlly:
        return 'No allies for the enemy';
      case ScoreFactor.borderPressure:
        return 'Border pressure';
      case ScoreFactor.revenge:
        return 'Revenge';
      case ScoreFactor.tradeValue:
        return 'Trade value';
      case ScoreFactor.workerDiscontent:
        return 'غضب العمال';
      case ScoreFactor.caution:
        return 'Caution';
      case ScoreFactor.supplyRisk:
        return 'Supply risk';
      case ScoreFactor.coalitionRisk:
        return 'Coalition risk';
      case ScoreFactor.warExhaustion:
        return 'War exhaustion';
      case ScoreFactor.enemyWeakness:
        return 'Enemy weakness';
      case ScoreFactor.distance:
        return 'Distance';
      case ScoreFactor.fortification:
        return 'Fortifications';
      case ScoreFactor.reputation:
        return 'Reputation';
      case ScoreFactor.treasury:
        return 'Treasury';
      case ScoreFactor.manpower:
        return 'Manpower';
      case ScoreFactor.allySupport:
        return 'Ally support';
      case ScoreFactor.betrayalMemory:
        return 'Memory of betrayal';
      case ScoreFactor.goalAlignment:
        return 'National goal';
      case ScoreFactor.aggression:
        return 'Aggression';
      default:
        return 'Another factor';
    }
  }

  static int _roundHalfEven(double value) {
    final double floor = value.floorToDouble();
    final double diff = value - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return floor.toInt().isEven ? floor.toInt() : floor.toInt() + 1;
  }
}
