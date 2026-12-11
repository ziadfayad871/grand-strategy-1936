using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Narrative
{
    /// <summary>
    /// On losing, name the moment and the cause. The cause is read from the attacker's recorded decision and the
    /// moment is the event that actually took the capital or broke the army, not a guess.
    /// </summary>
    public sealed class DefeatFinding
    {
        public bool Found;
        public long Tick;
        public string DateText;
        public string Cause;
        public string Explanation;
        public int DecisionId = -1;
    }

    public static class DefeatAnalysis
    {
        public static DefeatFinding Analyse(WorldState world, byte nation)
        {
            DefeatFinding finding = new DefeatFinding();
            SimEvent worst = default;
            bool hasWorst = false;
            for (int i = 0; i < world.Events.Count; i++)
            {
                SimEvent evt = world.Events[i];
                if (evt.Type != EventType.NationDefeated) continue;
                if (evt.Target != nation) continue;
                worst = evt;
                hasWorst = true;
            }
            if (!hasWorst)
            {
                int worstCasualties = -1;
                for (int i = 0; i < world.Events.Count; i++)
                {
                    SimEvent evt = world.Events[i];
                    if (evt.Type != EventType.BattleFought) continue;
                    if (evt.Target != nation && evt.Actor != nation) continue;
                    if (evt.Value <= worstCasualties) continue;
                    worstCasualties = evt.Value;
                    worst = evt;
                    hasWorst = true;
                }
            }
            if (!hasWorst)
            {
                finding.Cause = "لم تُهزم بعد";
                return finding;
            }

            finding.Found = true;
            finding.Tick = worst.Tick;
            finding.DateText = ArabicText.DateAt(worst.Tick);
            NationState actor = world.Nation(worst.Actor);
            NationState self = world.Nation(nation);
            NationState target = world.Nation(worst.Target);
            string actorName = actor != null ? actor.NameArabic : "";
            string selfName = self != null ? self.NameArabic : "";

            if (worst.Type == EventType.NationDefeated)
                finding.Cause = "سقطت العاصمة في " + finding.DateText + " أمام " + actorName;
            else
                finding.Cause = "أثقل هزيمة كانت في " + finding.DateText + " بخسارة " + ArabicText.Digits(worst.Value) + " ألف رجل أمام " + actorName;

            DecisionRecord record = null;
            if (actor != null)
            {
                List<DecisionRecord> decisions = world.Decisions.ForNation(actor.Id);
                for (int i = decisions.Count - 1; i >= 0; i--)
                {
                    DecisionRecord candidate = decisions[i];
                    if (candidate.Action != ActionType.AttackProvince) continue;
                    if (candidate.TargetNation != nation) continue;
                    record = candidate;
                    break;
                }
            }
            if (record != null)
            {
                finding.DecisionId = record.Id;
                finding.Explanation = "قرار " + actorName + " في " + ArabicText.DateAt(record.Tick) + " بدرجة " +
                    ArabicText.Signed(record.Score) + "، وأقوى عامل فيه " +
                    ExplanationPanel.FactorLabel(record.Factors.Length > 0 ? record.Factors[0].Factor : ScoreFactor.None) + ".";
            }
            else
            {
                finding.Explanation = "لا يوجد سجل قرار مطابق، والسبب مسجَّل من الحدث وحده.";
            }
            return finding;
        }
    }
}
