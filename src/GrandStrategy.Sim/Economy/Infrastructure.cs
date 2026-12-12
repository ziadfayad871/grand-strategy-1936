using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>How well a country's provinces are joined up, and what the army gets out of it.</summary>
    public sealed class InfrastructureReport
    {
        public int Provinces;
        public int Roads;
        public int Railways;
        public int Ports;
        public int Forts;
        public int AverageSupply;
        public int AverageMarch;        // percent faster than open ground
        public List<ProvinceState> Weakest = new List<ProvinceState>();   // the supply holes worth building into
    }

    /// <summary>
    /// Infrastructure. Roads and railways are not decoration: the march system reads the building in the province an
    /// army enters and moves faster for it, and the supply network leaves a province short when it is far from the
    /// capital. This reads those real numbers back out so the screen can say where the next road should go.
    /// </summary>
    public static class Infrastructure
    {
        public static InfrastructureReport Of(Simulation simulation, NationState nation)
        {
            InfrastructureReport report = new InfrastructureReport();
            if (simulation == null || nation == null) return report;
            WorldState world = simulation.World;
            List<KeyValuePair<int, ProvinceState>> supply = new List<KeyValuePair<int, ProvinceState>>();
            long supplySum = 0;
            double marchSum = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation.Id) continue;
                report.Provinces++;
                if (province.BuildProgress >= 100)
                {
                    if (province.Building == (byte)BuildingKind.Roads) report.Roads++;
                    else if (province.Building == (byte)BuildingKind.Railway) report.Railways++;
                    else if (province.Building == (byte)BuildingKind.Port) report.Ports++;
                    else if (province.Building == (byte)BuildingKind.Walls) report.Forts++;
                }
                supplySum += province.SupplyLevel;
                marchSum += Buildings.MovementBonus(province.Building);
                supply.Add(new KeyValuePair<int, ProvinceState>(province.SupplyLevel, province));
            }
            report.AverageSupply = report.Provinces == 0 ? 0 : (int)(supplySum / report.Provinces);
            report.AverageMarch = report.Provinces == 0 ? 0 : (int)Math.Round(marchSum * 100 / report.Provinces);
            supply.Sort(delegate (KeyValuePair<int, ProvinceState> a, KeyValuePair<int, ProvinceState> b)
            {
                int byLevel = a.Key.CompareTo(b.Key);
                return byLevel != 0 ? byLevel : a.Value.Id.CompareTo(b.Value.Id);
            });
            for (int i = 0; i < supply.Count && i < 3; i++) report.Weakest.Add(supply[i].Value);
            return report;
        }
    }
}
