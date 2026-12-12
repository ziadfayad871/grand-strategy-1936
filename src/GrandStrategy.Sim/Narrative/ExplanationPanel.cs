using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Narrative
{
    public sealed class ExplainedFactor
    {
        public string Label;
        /// <summary>The same factor in Arabic, for the Arabic interface.</summary>
        public string LabelArabic;
        public double RawValue;
        public double Weight;
        public double Points;
        public string PointsText;
    }

    public sealed class ExplainedAlternative
    {
        public string Label;
        /// <summary>The same alternative in Arabic.</summary>
        public string LabelArabic;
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
        public string NationNameArabic;
        public string TargetName;
        public string TargetNameArabic;
        public string ActionLabel;
        /// <summary>The action in Arabic, so the Arabic screen never prints an English verb.</summary>
        public string ActionLabelArabic;
        public string DateText;
        public string Summary;
        /// <summary>The same explanation written in Arabic: the interface shows one or the other, never a mix.</summary>
        public string SummaryArabic;
        public string ScoreText;
        public double WeightAggression;
        public double WeightCaution;
        public double WeightTrade;
        public double WeightRevenge;
        public List<ExplainedFactor> Factors = new List<ExplainedFactor>();
        public List<ExplainedAlternative> Alternatives = new List<ExplainedAlternative>();
        public List<string> Counterfactuals = new List<string>();
        public List<string> CounterfactualsArabic = new List<string>();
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
                NationName = actor != null ? DisplayName(actor) : "",
                NationNameArabic = actor != null ? DisplayNameArabic(actor) : "",
                TargetName = other != null ? DisplayName(other) : "",
                TargetNameArabic = other != null ? DisplayNameArabic(other) : "",
                ActionLabel = ActionLabel(record.Action),
                ActionLabelArabic = ActionLabelArabic(record.Action),
                DateText = DateEnglish(record.Tick),
                ScoreText = SignedEnglish(record.Score),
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
                    LabelArabic = FactorLabelArabic(sorted[i].Factor),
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
                    LabelArabic = ActionLabelArabic(alternative.Action),
                    Score = alternative.Score,
                    Chosen = alternative.Action == record.Action && alternative.TargetProvince == record.TargetProvince,
                    ScoreText = ArabicText.Signed(alternative.Score)
                });
            }
            explanation.Alternatives.Sort((a, b) => b.Score.CompareTo(a.Score));

            explanation.Summary = BuildSummary(explanation, record);
            explanation.SummaryArabic = BuildSummaryArabic(explanation, record);
            explanation.Counterfactuals = BuildCounterfactuals(explanation, record);
            explanation.CounterfactualsArabic = BuildCounterfactualsArabic(explanation, record);
            return explanation;
        }

        /// <summary>The interface is English, so the panel names a nation by its English name and prints plain digits.</summary>
        private static string DisplayName(NationState nation)
        {
            return string.IsNullOrEmpty(nation.Name) ? nation.NameArabic : nation.Name;
        }

        private static readonly string[] MonthsEnglish =
        {
            "January", "February", "March", "April", "May", "June",
            "July", "August", "September", "October", "November", "December"
        };

        private static string DateEnglish(long tick)
        {
            GameDate date = GameTime.DateAt(tick);
            int index = date.Month - 1;
            string month = index >= 0 && index < MonthsEnglish.Length ? MonthsEnglish[index] : "";
            return date.Day + " " + month + " " + date.Year;
        }

        private static string SignedEnglish(double value)
        {
            long rounded = (long)System.Math.Round(value);
            return (rounded >= 0 ? "+" : "-") + System.Math.Abs(rounded).ToString(System.Globalization.CultureInfo.InvariantCulture);
        }

        private static string BuildSummary(Explanation explanation, DecisionRecord record)
        {
            if (explanation.Factors.Count == 0) return "";
            ExplainedFactor first = explanation.Factors[0];
            string text = explanation.NationName + " decided to " + explanation.ActionLabel;
            if (!string.IsNullOrEmpty(explanation.TargetName)) text += " " + explanation.TargetName;
            text += " because " + first.Label + " gave " + first.PointsText;
            int positive = 0;
            for (int i = 0; i < explanation.Factors.Count; i++)
            {
                if (explanation.Factors[i].Points <= 0) continue;
                if (positive == 0) { positive++; continue; }
                text += ", and " + explanation.Factors[i].Label + " " + explanation.Factors[i].PointsText;
                positive++;
                if (positive >= 3) break;
            }
            return text + ". Total " + explanation.ScoreText + " on " + explanation.DateText + ".";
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
                result.Add("If " + factor.Label + (factor.Points > 0 ? " had been halved" : " had risen") +
                           ", the score would have been " + SignedEnglish(changed) +
                           " instead of " + SignedEnglish(record.Score) + ".");
            }
            if (result.Count == 0)
                result.Add("No single factor was enough to change the decision: the gap between the best alternative and the chosen score " +
                           ArabicText.Signed(record.Score - HighestAlternative(record)) + ".");
            return result;
        }


        private static readonly string[] MonthsArabic =
        {
            "يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
            "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"
        };

        private static string DateArabic(long tick)
        {
            GameDate date = GameTime.DateAt(tick);
            int index = date.Month - 1;
            string month = index >= 0 && index < MonthsArabic.Length ? MonthsArabic[index] : "";
            return date.Day + " " + month + " " + date.Year;
        }

        private static string DisplayNameArabic(NationState nation)
        {
            return string.IsNullOrEmpty(nation.NameArabic) ? nation.Name : nation.NameArabic;
        }

        /// <summary>The summary in Arabic, built from the same record: the same factors, the same numbers.</summary>
        private static string BuildSummaryArabic(Explanation explanation, DecisionRecord record)
        {
            if (explanation.Factors.Count == 0) return "";
            // no verb agrees with a factor name here: the factor is named, then its points, so the sentence
            // reads the same whether the factor is masculine, feminine or plural
            string text = explanation.NationNameArabic + ": " + explanation.ActionLabelArabic;
            if (!string.IsNullOrEmpty(explanation.TargetNameArabic)) text += " " + explanation.TargetNameArabic;
            text += ". العوامل اللي رجّحت القرار: " + explanation.Factors[0].LabelArabic + " " + explanation.Factors[0].PointsText;
            int positive = 0;
            for (int i = 0; i < explanation.Factors.Count; i++)
            {
                if (explanation.Factors[i].Points <= 0) continue;
                if (positive == 0) { positive++; continue; }
                text += "، " + explanation.Factors[i].LabelArabic + " " + explanation.Factors[i].PointsText;
                positive++;
                if (positive >= 3) break;
            }
            return text + ". المجموع " + explanation.ScoreText + " في " + DateArabic(record.Tick) + ".";
        }

        private static List<string> BuildCounterfactualsArabic(Explanation explanation, DecisionRecord record)
        {
            List<string> result = new List<string>();
            for (int i = 0; i < explanation.Factors.Count && result.Count < 3; i++)
            {
                ExplainedFactor factor = explanation.Factors[i];
                if (Math.Abs(factor.Points) < 3) continue;
                double swing = factor.Points * 0.5;
                double changed = record.Score - swing;
                result.Add(factor.Points > 0
                    ? "لو نقاط «" + factor.LabelArabic + "» اتقلّت للنص: " + SignedEnglish(changed) +
                      " بدل " + SignedEnglish(record.Score) + "."
                    : "لو نقاط «" + factor.LabelArabic + "» زادت: " + SignedEnglish(changed) +
                      " بدل " + SignedEnglish(record.Score) + ".");
            }
            if (result.Count == 0)
                result.Add("مفيش عامل واحد كان كفاية يغيّر القرار: الفرق بين أحسن بديل والقرار اللي اتاخد " +
                           ArabicText.Signed(record.Score - HighestAlternative(record)) + ".");
            return result;
        }

        /// <summary>The action in Arabic: the Arabic screen prints this one.</summary>
        public static string ActionLabelArabic(ActionType action)
        {
            switch (action)
            {
                case ActionType.AttackProvince: return "يهجم على";
                case ActionType.MoveArmy: return "يحرّك جيش ناحية";
                case ActionType.RecruitArmy: return "يجنّد جيش";
                case ActionType.BuildFortification: return "يبني تحصينات في";
                case ActionType.OfferPeace: return "يطلب السلام من";
                case ActionType.ProposeAlliance: return "يعرض تحالف على";
                case ActionType.FundRebels: return "يموّل متمردين في";
                case ActionType.RunSpyMission: return "يبعت جاسوس إلى";
                case ActionType.RaiseTaxes: return "يرفع الضرايب";
                case ActionType.LowerTaxes: return "يقلل الضرايب";
                case ActionType.MergeArmies: return "يضم الجيوش";
                default: return "يستنى";
            }
        }

        public static string FactorLabelArabic(ScoreFactor factor)
        {
            switch (factor)
            {
                case ScoreFactor.ForceBalance: return "التفوق العسكري";
                case ScoreFactor.ProvinceWealth: return "ثروة الولايات";
                case ScoreFactor.NoAlly: return "مفيش حلفاء للعدو";
                case ScoreFactor.BorderPressure: return "ضغط الحدود";
                case ScoreFactor.Revenge: return "الانتقام";
                case ScoreFactor.TradeValue: return "قيمة التجارة";
                case ScoreFactor.WorkerDiscontent: return "غضب العمال";
                case ScoreFactor.Caution: return "الحذر";
                case ScoreFactor.SupplyRisk: return "خطر الإمداد";
                case ScoreFactor.CoalitionRisk: return "خطر التحالفات";
                case ScoreFactor.WarExhaustion: return "إجهاد الحرب";
                case ScoreFactor.EnemyWeakness: return "ضعف العدو";
                case ScoreFactor.Distance: return "المسافة";
                case ScoreFactor.Fortification: return "التحصينات";
                case ScoreFactor.Reputation: return "السمعة";
                case ScoreFactor.Treasury: return "الخزانة";
                case ScoreFactor.Manpower: return "القوى البشرية";
                case ScoreFactor.AllySupport: return "دعم الحلفاء";
                case ScoreFactor.BetrayalMemory: return "ذاكرة الخيانة";
                case ScoreFactor.GoalAlignment: return "الهدف الوطني";
                case ScoreFactor.Aggression: return "العدوانية";
                default: return "عامل تاني";
            }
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
                case ActionType.AttackProvince: return "attack";
                case ActionType.MoveArmy: return "move an army toward";
                case ActionType.RecruitArmy: return "recruit an army";
                case ActionType.BuildFortification: return "build fortifications in";
                case ActionType.OfferPeace: return "ask for peace from";
                case ActionType.ProposeAlliance: return "offer an alliance to";
                case ActionType.FundRebels: return "fund rebels in";
                case ActionType.RunSpyMission: return "send a spy to";
                case ActionType.RaiseTaxes: return "raise taxes";
                case ActionType.LowerTaxes: return "lower taxes";
                case ActionType.MergeArmies: return "merge armies";
                default: return "wait";
            }
        }

        public static string FactorLabel(ScoreFactor factor)
        {
            switch (factor)
            {
                case ScoreFactor.ForceBalance: return "Military superiority";
                case ScoreFactor.ProvinceWealth: return "Province wealth";
                case ScoreFactor.NoAlly: return "No allies for the enemy";
                case ScoreFactor.BorderPressure: return "Border pressure";
                case ScoreFactor.Revenge: return "Revenge";
                case ScoreFactor.TradeValue: return "Trade value";
                case ScoreFactor.WorkerDiscontent: return "غضب العمال";
                case ScoreFactor.Caution: return "Caution";
                case ScoreFactor.SupplyRisk: return "Supply risk";
                case ScoreFactor.CoalitionRisk: return "Coalition risk";
                case ScoreFactor.WarExhaustion: return "War exhaustion";
                case ScoreFactor.EnemyWeakness: return "Enemy weakness";
                case ScoreFactor.Distance: return "Distance";
                case ScoreFactor.Fortification: return "Fortifications";
                case ScoreFactor.Reputation: return "Reputation";
                case ScoreFactor.Treasury: return "Treasury";
                case ScoreFactor.Manpower: return "Manpower";
                case ScoreFactor.AllySupport: return "Ally support";
                case ScoreFactor.BetrayalMemory: return "Memory of betrayal";
                case ScoreFactor.GoalAlignment: return "National goal";
                case ScoreFactor.Aggression: return "Aggression";
                default: return "Another factor";
            }
        }
    }
}
