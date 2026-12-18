// Port of src/GrandStrategy.Sim/Narrative/DefeatAnalysis.cs.
import '../sim_events.dart';
import '../sim_model.dart';
import 'arabic_text.dart';
import 'explanation_panel.dart';

class DefeatFinding {
  bool found = false;
  int tick = 0;
  String dateText = '';
  String cause = '';
  String explanation = '';
  int decisionId = -1;
}

class DefeatAnalysis {
  static DefeatFinding analyse(WorldState world, int nation) {
    final DefeatFinding finding = DefeatFinding();
    SimEvent? worst;
    bool hasWorst = false;
    for (int i = 0; i < world.events.count; i++) {
      final SimEvent evt = world.events[i];
      if (evt.type != EventType.nationDefeated) continue;
      if (evt.target != nation) continue;
      worst = evt;
      hasWorst = true;
    }
    if (!hasWorst) {
      int worstCasualties = -1;
      for (int i = 0; i < world.events.count; i++) {
        final SimEvent evt = world.events[i];
        if (evt.type != EventType.battleFought) continue;
        if (evt.target != nation && evt.actor != nation) continue;
        if (evt.value <= worstCasualties) continue;
        worstCasualties = evt.value;
        worst = evt;
        hasWorst = true;
      }
    }
    if (!hasWorst) {
      finding.cause = 'Not defeated yet';
      return finding;
    }

    final SimEvent event = worst!;
    finding.found = true;
    finding.tick = event.tick;
    finding.dateText = ArabicText.dateAt(event.tick);
    final NationState? actor = world.nation(event.actor);
    final NationState? self = world.nation(nation);
    final String actorName = actor != null ? actor.nameArabic : '';
    final String selfName = self != null ? self.nameArabic : '';

    if (event.type == EventType.nationDefeated) {
      finding.cause = 'The capital fell on ${finding.dateText} to $actorName';
    } else {
      finding.cause =
          'The heaviest defeat was on ${finding.dateText} losing ${ArabicText.digits(event.value)}k men to $actorName';
    }

    DecisionRecord? record;
    if (actor != null) {
      final List<DecisionRecord> decisions = world.decisions.forNation(actor.id);
      for (int i = decisions.length - 1; i >= 0; i--) {
        final DecisionRecord candidate = decisions[i];
        if (candidate.action != ActionType.attackProvince) continue;
        if (candidate.targetNation != nation) continue;
        record = candidate;
        break;
      }
    }
    if (record != null) {
      finding.decisionId = record.id;
      finding.explanation =
          'Decision by $actorName on ${ArabicText.dateAt(record.tick)}, score ${ArabicText.signed(record.score)}, strongest factor ${ExplanationPanel.factorLabel(record.factors.isNotEmpty ? record.factors[0].factor : ScoreFactor.none)}.';
    } else {
      finding.explanation =
          'No matching decision record; the reason comes from the event alone.';
    }
    return finding;
  }
}
