using System.Collections.Generic;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>The water a nation has and the water its people drink, in the same ration the province production
    /// uses, plus the dams that change both numbers.</summary>
    public sealed class WaterReport
    {
        public double Supply;
        public double Need;
        public List<ProvinceState> Dams = new List<ProvinceState>();
        public List<ProvinceState> Stressed = new List<ProvinceState>();   // the three thirstiest provinces

        /// <summary>How much of what the country drinks it actually makes, 0..100.</summary>
        public double Percent { get { return Need <= 0 ? 100 : System.Math.Min(100.0, Supply / Need * 100.0); } }
    }

    public static class WaterSystem
    {
        public static WaterReport Of(Simulation simulation, NationState nation)
        {
            WaterReport report = new WaterReport();
            if (simulation == null || nation == null) return report;
            WorldState world = simulation.World;
            SimulationConfig config = simulation.Config;
            List<KeyValuePair<double, ProvinceState>> ratios = new List<KeyValuePair<double, ProvinceState>>();
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation.Id) continue;
                double need = System.Math.Max(1.0, province.Population / (double)config.PeoplePerWaterUnit);
                double supply = ProductionSystem.WaterOutput(simulation, province);
                report.Need += need;
                report.Supply += supply;
                if (province.Building == (byte)BuildingKind.Dam) report.Dams.Add(province);
                // rank by the size of the shortfall, not its ratio: a crowded province at 85% is the one that hurts
                ratios.Add(new KeyValuePair<double, ProvinceState>(supply - need, province));
            }
            ratios.Sort(delegate (KeyValuePair<double, ProvinceState> a, KeyValuePair<double, ProvinceState> b)
            {
                int byRatio = a.Key.CompareTo(b.Key);
                return byRatio != 0 ? byRatio : a.Value.Id.CompareTo(b.Value.Id);
            });
            for (int i = 0; i < ratios.Count && i < 3; i++) report.Stressed.Add(ratios[i].Value);
            return report;
        }
    }
}
