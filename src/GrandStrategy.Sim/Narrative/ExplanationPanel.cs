using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Narrative
{
    public sealed class ExplainedFactor
    {
        public string Label;
        public double RawValue;
        public double Weight;
        public double Points;
        public string PointsText;
    }

    public sealed class ExplainedAlternative
    {
        public string Label;
        public double Score;
        public bool Chosen;
        public string ScoreText;
    }

    /// <summary>
    /// The "why did you attack me" panel, built only from a recorded decision: the nation's four weights, every
    /// factor that produced the score, what the alternatives scored, and counterfactuals computed from the same
    /// arithmetic. If a number is not in the record it cannot appear here.
    /// </summary>
    public sealed class Explanation
    {
        public string NationName;
        public string TargetName;
        public string ActionLabel;
        public string DateText;
        public string Summary;
        public string ScoreText;
        public double WeightAggression;
        public double WeightCaution;
        public double WeightTrade;
        public double WeightRevenge;
        public List<ExplainedFactor> Factors = new List<ExplainedFactor>();
        public List<ExplainedAlternative> Alternatives = new List<ExplainedAlternative>();
        public List<string> Counterfactuals = new List<string>();
        public int DecisionId;
    }

    public static class ExplanationPanel
    {
        public static Explanation Explain(WorldState world, byte nation, byte target, ActionType action)
        {
            DecisionRecord record = world.Decisions.LatestAgainst(nation, target, action);
            if (record == null) record = world.Decisions.LatestFor(nation);
            if (record == null) return null;

            NationState actor = world.Nation(record.Nation);
            NationState other = world.Nation(record.TargetNation);
            Explanation explanation = new Explanation
            {
                DecisionId = record.Id,
                NationName = actor != null ? actor.NameArabic : "",
                TargetName = other != null ? other.NameArabic : "",
                ActionLabel = ActionLabel(record.Action),
                DateText = ArabicText.DateAt(record.Tick),
                ScoreText = ArabicText.Signed(record.Score),
                WeightAggression = record.WeightAggression,
                WeightCaution = record.WeightCaution,
                WeightTrade = record.WeightTrade,
                WeightRevenge = record.WeightRevenge
            };

            List<ScoreContribution> sorted = new List<ScoreContribution>(record.Factors);
            sorted.Sort((a, b) => Math.Abs(b.Points).CompareTo(Math.Abs(a.Points)));
            for (int i = 0; i < sorted.Count; i++)
            {
                explanation.Factors.Add(new ExplainedFactor
                {
                    Label = FactorLabel(sorted[i].Factor),
                    RawValue = sorted[i].RawValue,
                    Weight = sorted[i].Weight,
                    Points = sorted[i].Points,
                    PointsText = ArabicText.Signed(sorted[i].Points)
                });
            }

            for (int i = 0; i < record.Alternatives.Length; i++)
            {
                ScoredAlternative alternative = record.Alternatives[i];
                explanation.Alternatives.Add(new ExplainedAlternative
                {
                    Label = ActionLabel(alternative.Action),
                    Score = alternative.Score,
                    Chosen = alternative.Action == record.Action && alternative.TargetProvince == record.TargetProvince,
                    ScoreText = ArabicText.Signed(alternative.Score)
                });
            }
            explanation.Alternatives.Sort((a, b) => b.Score.CompareTo(a.Score));

            explanation.Summary = BuildSummary(explanation, record);
            explanation.Counterfactuals = BuildCounterfactuals(explanation, record);
            return explanation;
        }

        private static string BuildSummary(Explanation explanation, DecisionRecord record)
        {
            if (explanation.Factors.Count == 0) return "";
            ExplainedFactor first = explanation.Factors[0];
            string text = "قررت " + explanation.NationName + " " + explanation.ActionLabel;
            if (!string.IsNullOrEmpty(explanation.TargetName)) text += " " + explanation.TargetName;
            text += " لأن " + first.Label + " أعطت " + first.PointsText;
            int positive = 0;
            for (int i = 0; i < explanation.Factors.Count; i++)
            {
                if (explanation.Factors[i].Points <= 0) continue;
                if (positive == 0) { positive++; continue; }
                text += "، و" + explanation.Factors[i].Label + " " + explanation.Factors[i].PointsText;
                positive++;
                if (positive >= 3) break;
            }
            return text + ". المجموع " + explanation.ScoreText + " في " + explanation.DateText + ".";
        }

        /// <summary>
        /// Counterfactuals use the recorded weights and raw values, so they are arithmetic on what happened rather
        /// than a story about what might have happened.
        /// </summary>
        private static List<string> BuildCounterfactuals(Explanation explanation, DecisionRecord record)
        {
            List<string> result = new List<string>();
            for (int i = 0; i < explanation.Factors.Count && result.Count < 3; i++)
            {
                ExplainedFactor factor = explanation.Factors[i];
                if (Math.Abs(factor.Points) < 3) continue;
                double swing = factor.Points * 0.5;
                double changed = record.Score - swing;
                string direction = factor.Points > 0 ? "نصفت" : "زادت";
                result.Add("لو " + direction + " " + factor.Label + " لكانت الدرجة " + ArabicText.Signed(changed) +
                           " بدل " + ArabicText.Signed(record.Score) + ".");
            }
            if (result.Count == 0)
                result.Add("لم يكن أي عامل وحده كافيًا لتغيير القرار: الفارق بين أعلى بديل والدرجة المختارة " +
                           ArabicText.Signed(record.Score - HighestAlternative(record)) + ".");
            return result;
        }

        private static double HighestAlternative(DecisionRecord record)
        {
            double best = double.MinValue;
            for (int i = 0; i < record.Alternatives.Length; i++)
            {
                ScoredAlternative alternative = record.Alternatives[i];
                if (alternative.Action == record.Action && alternative.TargetProvince == record.TargetProvince) continue;
                if (alternative.Score > best) best = alternative.Score;
            }
            return best == double.MinValue ? record.Score : best;
        }

        public static string ActionLabel(ActionType action)
        {
            switch (action)
            {
                case ActionType.AttackProvince: return "مهاجمة";
                case ActionType.MoveArmy: return "تحريك جيش نحو";
                case ActionType.RecruitArmy: return "تجنيد جيش";
                case ActionType.BuildFortification: return "بناء تحصينات في";
                case ActionType.OfferPeace: return "طلب الصلح من";
                case ActionType.ProposeAlliance: return "عرض تحالف على";
                case ActionType.FundRebels: return "تمويل rebels في";
                case ActionType.RunSpyMission: return "إرسال جاسوس إلى";
                case ActionType.RaiseTaxes: return "رفع الضرائب";
                case ActionType.LowerTaxes: return "خفض الضرائب";
                case ActionType.MergeArmies: return "دمج الجيوش";
                default: return "الانتظار";
            }
        }

        public static string FactorLabel(ScoreFactor factor)
        {
            switch (factor)
            {
                case ScoreFactor.ForceBalance: return "التفوق العسكري";
                case ScoreFactor.ProvinceWealth: return "غنى الولاية";
                case ScoreFactor.NoAlly: return "غياب حلفاء الخصم";
                case ScoreFactor.BorderPressure: return "ضغط الحدود";
                case ScoreFactor.Revenge: return "الانتقام";
                case ScoreFactor.TradeValue: return "قيمة التجارة";
                case ScoreFactor.Caution: return "الحذر";
                case ScoreFactor.SupplyRisk: return "خطر الإمداد";
                case ScoreFactor.CoalitionRisk: return "خطر التحالف ضدها";
                case ScoreFactor.WarExhaustion: return "إنهاك الحرب";
                case ScoreFactor.EnemyWeakness: return "ضعف الخصم";
                case ScoreFactor.Distance: return "المسافة";
                case ScoreFactor.Fortification: return "التحصينات";
                case ScoreFactor.Reputation: return "السمعة";
                case ScoreFactor.Treasury: return "الخزانة";
                case ScoreFactor.Manpower: return "قوة البشر";
                case ScoreFactor.AllySupport: return "دعم الحلفاء";
                case ScoreFactor.BetrayalMemory: return "ذاكرة الخيانة";
                case ScoreFactor.GoalAlignment: return "الهدف الوطني";
                case ScoreFactor.Aggression: return "العدوانية";
                default: return "عامل آخر";
            }
        }
    }
}
