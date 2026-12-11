using System;
using System.Collections.Generic;

namespace GrandStrategy.Sim.Ai
{
    public readonly struct ScoreContribution
    {
        public readonly ScoreFactor Factor;
        public readonly double RawValue;   // the quantity read from world state, before weighting
        public readonly double Weight;     // the nation's weight that applied to it
        public readonly double Points;     // RawValue * Weight, the number that entered the total

        public ScoreContribution(ScoreFactor factor, double rawValue, double weight, double points)
        {
            Factor = factor;
            RawValue = rawValue;
            Weight = weight;
            Points = points;
        }
    }

    public readonly struct ScoredAlternative
    {
        public readonly ActionType Action;
        public readonly byte TargetNation;
        public readonly int TargetProvince;
        public readonly double Score;

        public ScoredAlternative(ActionType action, byte targetNation, int targetProvince, double score)
        {
            Action = action;
            TargetNation = targetNation;
            TargetProvince = targetProvince;
            Score = score;
        }
    }

    /// <summary>
    /// The persisted reason for one decision: who decided, when, what they chose, every factor that went into
    /// the chosen score, and what the alternatives scored. "Why did you attack me?" is answered from this row
    /// and nothing else.
    /// </summary>
    public sealed class DecisionRecord
    {
        public int Id;
        public long Tick;
        public byte Nation;
        public ActionType Action;
        public byte TargetNation;
        public int TargetProvince;
        public double Score;
        public double WeightAggression;
        public double WeightCaution;
        public double WeightTrade;
        public double WeightRevenge;
        public ScoreContribution[] Factors = Array.Empty<ScoreContribution>();
        public ScoredAlternative[] Alternatives = Array.Empty<ScoredAlternative>();
        public bool Chosen;

        public double FactorPoints(ScoreFactor factor)
        {
            for (int i = 0; i < Factors.Length; i++) if (Factors[i].Factor == factor) return Factors[i].Points;
            return 0;
        }

        public bool TryGetFactor(ScoreFactor factor, out ScoreContribution contribution)
        {
            for (int i = 0; i < Factors.Length; i++)
            {
                if (Factors[i].Factor == factor) { contribution = Factors[i]; return true; }
            }
            contribution = default;
            return false;
        }
    }
}
