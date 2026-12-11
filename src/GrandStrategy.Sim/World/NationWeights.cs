namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// The four weights every nation scores its options with. They are the whole personality: two nations in the
    /// same situation decide differently only because these numbers differ, and the explanation panel shows them.
    /// </summary>
    public struct NationWeights
    {
        public double Aggression; // 0..1 appetite for war and expansion
        public double Caution;    // 0..1 weight on risk, supply and retaliation
        public double Trade;      // 0..1 weight on wealth and peaceful gain
        public double Revenge;    // 0..1 weight on settling old scores

        public NationWeights(double aggression, double caution, double trade, double revenge)
        {
            Aggression = aggression;
            Caution = caution;
            Trade = trade;
            Revenge = revenge;
        }

        public static NationWeights Balanced { get { return new NationWeights(0.5, 0.5, 0.5, 0.3); } }
    }
}
