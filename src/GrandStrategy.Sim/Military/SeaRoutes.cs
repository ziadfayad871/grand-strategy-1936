using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Map;

namespace GrandStrategy.Sim.Military
{
    /// <summary>
    /// Open-water hops between coastal provinces, built from the map geometry rather than authored.
    /// A hop is only possible from a coast, and only within a fixed distance, which is how a metropole supplies
    /// an overseas province and how an army crosses a narrow sea. The distance is a design choice, not history,
    /// and it is written down in docs/balance.md.
    /// </summary>
    public sealed class SeaRoutes
    {
        private readonly int[] _start;
        private readonly int[] _links;

        public SeaRoutes(ProvinceMap map, int maxDegrees, int maxLinks)
        {
            int count = map.ProvinceCount;
            List<int>[] lists = new List<int>[count];
            double maxSquared = (double)maxDegrees * maxDegrees;
            for (int i = 0; i < count; i++)
            {
                ProvinceDefinition from = map.Provinces[i];
                if (!from.IsCoastal) continue;
                List<KeyValuePair<double, int>> candidates = new List<KeyValuePair<double, int>>();
                for (int j = 0; j < count; j++)
                {
                    if (i == j) continue;
                    ProvinceDefinition to = map.Provinces[j];
                    if (!to.IsCoastal) continue;
                    double dx = from.CenterLon - to.CenterLon;
                    double dy = from.CenterLat - to.CenterLat;
                    double d = dx * dx + dy * dy;
                    if (d > maxSquared) continue;
                    candidates.Add(new KeyValuePair<double, int>(d, j));
                }
                candidates.Sort((a, b) => a.Key != b.Key ? a.Key.CompareTo(b.Key) : a.Value.CompareTo(b.Value));
                lists[i] = new List<int>();
                for (int k = 0; k < candidates.Count && k < maxLinks; k++) lists[i].Add(candidates[k].Value);
            }

            _start = new int[count + 1];
            List<int> flat = new List<int>();
            for (int i = 0; i < count; i++)
            {
                _start[i] = flat.Count;
                if (lists[i] != null) flat.AddRange(lists[i]);
            }
            _start[count] = flat.Count;
            _links = flat.ToArray();
        }

        public int Count(int provinceId) { return _start[provinceId + 1] - _start[provinceId]; }

        public int At(int provinceId, int index) { return _links[_start[provinceId] + index]; }
    }
}
