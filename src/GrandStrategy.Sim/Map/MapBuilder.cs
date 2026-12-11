using System;
using System.Collections.Generic;

namespace GrandStrategy.Sim.Map
{
    /// <summary>Rings as produced by the data pipeline, before quantization.</summary>
    public sealed class ProvinceDraft
    {
        public byte NationId;
        public string Adm1Code;
        public string Name;
        public string NameArabic;
        public double CenterLon;
        public double CenterLat;
        public List<double[]> Rings = new List<double[]>(); // each ring: [lon0, lat0, lon1, lat1, ...]
        public byte Flags;
        public int Population;                                          // filled by the demography step
        public byte[] Religion = new byte[ReligionSlot.Count];
    }

    /// <summary>
    /// Builds a map file. Used only by the offline data pipeline; the game itself never edits the map at runtime.
    /// </summary>
    public sealed class MapBuilder
    {
        public string Era = "1936";
        public string SourceNote = "";
        public readonly List<NationDefinition> Nations = new List<NationDefinition>();
        public readonly List<ProvinceDraft> Provinces = new List<ProvinceDraft>();
        private readonly List<HashSet<int>> _adjacency = new List<HashSet<int>>();

        public byte AddNation(string tag, string name, string nameArabic, byte r, byte g, byte b, int capitalProvince)
        {
            if (Nations.Count >= 255) throw new InvalidOperationException("map format allows 255 nations");
            NationDefinition nation = new NationDefinition((byte)Nations.Count, tag, name, nameArabic, r, g, b, capitalProvince);
            Nations.Add(nation);
            return nation.Id;
        }

        public int AddProvince(byte nationId, string adm1Code, string name, string nameArabic, double centerLon, double centerLat, List<double[]> rings)
        {
            ProvinceDraft draft = new ProvinceDraft
            {
                NationId = nationId,
                Adm1Code = adm1Code,
                Name = name,
                NameArabic = nameArabic,
                CenterLon = centerLon,
                CenterLat = centerLat,
                Rings = rings
            };
            Provinces.Add(draft);
            _adjacency.Add(new HashSet<int>());
            return Provinces.Count - 1;
        }

        public void SetProvinceNation(int provinceId, byte nationId) { Provinces[provinceId].NationId = nationId; }

        public void SetCapital(int nationId, int provinceId) { Nations[nationId].CapitalProvince = provinceId; }

        public void AddAdjacency(int a, int b)
        {
            if (a == b || a < 0 || b < 0 || a >= Provinces.Count || b >= Provinces.Count) return;
            _adjacency[a].Add(b);
            _adjacency[b].Add(a);
        }

        public void ClearAdjacency(int provinceId) { _adjacency[provinceId].Clear(); }

        public int[] GetNeighbors(int provinceId)
        {
            int[] result = new int[_adjacency[provinceId].Count];
            _adjacency[provinceId].CopyTo(result);
            Array.Sort(result);
            return result;
        }

        /// <summary>Drops nations that ended up owning no province, so the map never lists an unplayable nation.
        /// Nation 0 (unclaimed) is always kept and province nation ids are renumbered to stay dense.</summary>
        public int RemoveEmptyNations()
        {
            int[] counts = new int[Nations.Count];
            for (int i = 0; i < Provinces.Count; i++) counts[Provinces[i].NationId]++;
            List<NationDefinition> kept = new List<NationDefinition>();
            byte[] remap = new byte[Nations.Count];
            for (int i = 0; i < Nations.Count; i++)
            {
                if (i == 0 || counts[i] > 0)
                {
                    remap[i] = (byte)kept.Count;
                    kept.Add(Nations[i]);
                }
                else remap[i] = 0;
            }
            int removed = Nations.Count - kept.Count;
            for (int i = 0; i < kept.Count; i++) kept[i].Id = (byte)i;
            for (int i = 0; i < Provinces.Count; i++) Provinces[i].NationId = remap[Provinces[i].NationId];
            Nations.Clear();
            Nations.AddRange(kept);
            return removed;
        }

        public byte[] Serialize() { return MapFormat.Write(this); }
    }
}
