using System;
using System.Collections.Generic;

namespace GrandStrategy.Sim.Map
{
    /// <summary>
    /// The loaded world map. Pure data: no Unity, no graphics. The client renders it, the simulation reasons over it.
    /// A tap becomes a province id here, in the same code the server runs, so device and server always agree.
    /// </summary>
    public sealed class ProvinceMap
    {
        public const int FormatVersion = 3;
        public const byte NeutralNation = 0;

        private const double CellSize = 4.0; // degrees; 90 x 45 cells over the world
        private const int CellCountX = 90;
        private const int CellCountY = 45;

        public string Era;
        public NationDefinition[] Nations;
        public ProvinceDefinition[] Provinces;
        public float MinLon;
        public float MinLat;
        public float MaxLon;
        public float MaxLat;
        public ulong Checksum;
        public string SourceNote;

        private int[] _adjacencyStart;   // CSR offsets, length ProvinceCount + 1
        private int[] _adjacencyIds;     // neighbour province ids
        private int[] _cellStart;        // CSR offsets, length CellCountX*CellCountY + 1
        private int[] _cellProvinceIds;  // province ids per cell

        public int ProvinceCount { get { return Provinces.Length; } }
        public int NationCount { get { return Nations.Length; } }

        public static ProvinceMap Load(string path)
        {
            return MapFormat.Read(System.IO.File.ReadAllBytes(path));
        }

        public static ProvinceMap FromBytes(byte[] bytes) { return MapFormat.Read(bytes); }

        internal void BuildIndexes(int[] adjacencyStart, int[] adjacencyIds)
        {
            _adjacencyStart = adjacencyStart;
            _adjacencyIds = adjacencyIds;
            BuildSpatialIndex();
        }

        private void BuildSpatialIndex()
        {
            int cells = CellCountX * CellCountY;
            int[] counts = new int[cells + 1];
            for (int i = 0; i < Provinces.Length; i++)
            {
                ProvinceDefinition p = Provinces[i];
                int x0, y0, x1, y1;
                CellRange(p, out x0, out y0, out x1, out y1);
                for (int y = y0; y <= y1; y++)
                    for (int x = x0; x <= x1; x++)
                        counts[y * CellCountX + x + 1]++;
            }
            for (int i = 0; i < cells; i++) counts[i + 1] += counts[i];

            _cellStart = counts;
            _cellProvinceIds = new int[counts[cells]];
            int[] cursor = new int[cells];
            for (int i = 0; i < Provinces.Length; i++)
            {
                ProvinceDefinition p = Provinces[i];
                int x0, y0, x1, y1;
                CellRange(p, out x0, out y0, out x1, out y1);
                for (int y = y0; y <= y1; y++)
                    for (int x = x0; x <= x1; x++)
                    {
                        int cell = y * CellCountX + x;
                        _cellProvinceIds[_cellStart[cell] + cursor[cell]++] = i;
                    }
            }
        }

        private void CellRange(ProvinceDefinition p, out int x0, out int y0, out int x1, out int y1)
        {
            x0 = ClampCellX((int)Math.Floor((p.MinLon + 180.0) / CellSize));
            x1 = ClampCellX((int)Math.Floor((p.MaxLon + 180.0) / CellSize));
            y0 = ClampCellY((int)Math.Floor((p.MinLat + 90.0) / CellSize));
            y1 = ClampCellY((int)Math.Floor((p.MaxLat + 90.0) / CellSize));
        }

        private static int ClampCellX(int v) { return v < 0 ? 0 : (v >= CellCountX ? CellCountX - 1 : v); }
        private static int ClampCellY(int v) { return v < 0 ? 0 : (v >= CellCountY ? CellCountY - 1 : v); }

        /// <summary>
        /// The tap-to-select rule. Exact polygon hit first; if the tap fell just off a coast and a tolerance is
        /// given, the nearest province centre within that tolerance wins. Returns -1 for open water.
        /// </summary>
        public int FindProvinceAt(double lon, double lat, double toleranceDegrees = 0.0)
        {
            if (lon < MinLon - toleranceDegrees || lon > MaxLon + toleranceDegrees ||
                lat < MinLat - toleranceDegrees || lat > MaxLat + toleranceDegrees) return -1;

            int cx = ClampCellX((int)Math.Floor((lon + 180.0) / CellSize));
            int cy = ClampCellY((int)Math.Floor((lat + 90.0) / CellSize));
            int cell = cy * CellCountX + cx;
            int start = _cellStart[cell], end = _cellStart[cell + 1];
            for (int i = start; i < end; i++)
            {
                int id = _cellProvinceIds[i];
                if (Provinces[id].ContainsPoint(lon, lat)) return id;
            }

            if (toleranceDegrees <= 0) return -1;

            double best = toleranceDegrees * toleranceDegrees;
            int bestId = -1;
            for (int i = start; i < end; i++)
            {
                int id = _cellProvinceIds[i];
                double d = Provinces[id].DistanceSquaredToCenter(lon, lat);
                if (d <= best) { best = d; bestId = id; }
            }
            return bestId;
        }

        public int[] Neighbors(int provinceId)
        {
            if (provinceId < 0 || provinceId >= ProvinceCount) return Array.Empty<int>();
            int start = _adjacencyStart[provinceId], end = _adjacencyStart[provinceId + 1];
            int[] result = new int[end - start];
            Array.Copy(_adjacencyIds, start, result, 0, result.Length);
            return result;
        }

        /// <summary>The neighbour at an index, without building a new array: the hot loops run over the whole map
        /// several times a tick, and an array per province per pass is what the garbage collector turns into a
        /// stutter on a phone.</summary>
        public int NeighborAt(int provinceId, int index)
        {
            return _adjacencyIds[_adjacencyStart[provinceId] + index];
        }

        public int NeighborCount(int provinceId)
        {
            return _adjacencyStart[provinceId + 1] - _adjacencyStart[provinceId];
        }

        public bool AreAdjacent(int a, int b)
        {
            if (a < 0 || b < 0 || a >= ProvinceCount || b >= ProvinceCount) return false;
            for (int i = _adjacencyStart[a]; i < _adjacencyStart[a + 1]; i++)
                if (_adjacencyIds[i] == b) return true;
            return false;
        }

        public NationDefinition Nation(byte nationId)
        {
            return nationId < Nations.Length ? Nations[nationId] : Nations[0];
        }

        public int FindNationByTag(string tag)
        {
            for (int i = 0; i < Nations.Length; i++)
                if (string.Equals(Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return i;
            return -1;
        }

        public int FindProvinceByAdm1(string adm1Code)
        {
            for (int i = 0; i < Provinces.Length; i++)
                if (string.Equals(Provinces[i].Adm1Code, adm1Code, StringComparison.OrdinalIgnoreCase)) return i;
            return -1;
        }

        public int[] CountProvincesPerNation()
        {
            int[] counts = new int[Nations.Length];
            for (int i = 0; i < Provinces.Length; i++) counts[Provinces[i].NationId]++;
            return counts;
        }

        /// <summary>Structural self-check. The map test fails loudly if a committed map file is malformed.</summary>
        public List<string> Validate()
        {
            List<string> problems = new List<string>();
            if (Provinces == null || Provinces.Length == 0) { problems.Add("map has no provinces"); return problems; }
            if (Nations == null || Nations.Length == 0) { problems.Add("map has no nations"); return problems; }
            if (_adjacencyStart == null || _adjacencyStart.Length != Provinces.Length + 1) problems.Add("adjacency index missing");

            for (int i = 0; i < Provinces.Length; i++)
            {
                ProvinceDefinition p = Provinces[i];
                if (p.Id != i) problems.Add("province " + i + " has id " + p.Id);
                if (p.NationId >= Nations.Length) problems.Add("province " + i + " (" + p.Name + ") points at nation " + p.NationId);
                if (p.RingStart == null || p.RingStart.Length == 0) problems.Add("province " + i + " has no rings");
                if (p.Points == null || p.Points.Length < 6) problems.Add("province " + i + " has too few points");
                if (p.CenterLon < -180.5 || p.CenterLon > 180.5) problems.Add("province " + i + " centre lon out of range");
                if (p.CenterLat < -90.5 || p.CenterLat > 90.5) problems.Add("province " + i + " centre lat out of range");
                if (p.MinLon > p.MaxLon || p.MinLat > p.MaxLat) problems.Add("province " + i + " has an inverted bbox");
                if (problems.Count > 40) { problems.Add("... stopping after 40 problems"); break; }
            }
            int[] owned = CountProvincesPerNation();
            for (int i = 0; i < Nations.Length; i++)
            {
                if (string.IsNullOrEmpty(Nations[i].Tag)) problems.Add("nation " + i + " has no tag");
                if (i == 0) continue; // the unclaimed slot owns nothing and needs no capital
                if (owned[i] == 0) { problems.Add("nation " + Nations[i].Tag + " owns no province"); continue; }
                if (Nations[i].CapitalProvince < 0 || Nations[i].CapitalProvince >= Provinces.Length)
                    problems.Add("nation " + Nations[i].Tag + " has no valid capital");
            }
            return problems;
        }

        public long ApproximatePointCount()
        {
            long total = 0;
            for (int i = 0; i < Provinces.Length; i++) total += Provinces[i].Points.Length / 2;
            return total;
        }
    }
}
