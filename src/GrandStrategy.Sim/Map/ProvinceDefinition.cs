using System;

namespace GrandStrategy.Sim.Map
{
    /// <summary>The religions a province can be counted in. The order is part of the map format.</summary>
    public static class ReligionSlot
    {
        public const int Muslim = 0;
        public const int Christian = 1;
        public const int Jewish = 2;
        public const int Hindu = 3;
        public const int Buddhist = 4;
        public const int Folk = 5;
        public const int None = 6;
        public const int Other = 7;
        public const int Count = 8;

        public static readonly string[] NameArabic =
        {
            "Muslims", "Christians", "Jews", "Hindus", "Buddhists", "Folk religions", "No religion", "Others"
        };

        public static int SlotOf(string bucket)
        {
            switch ((bucket ?? "").Trim().ToLowerInvariant())
            {
                case "muslim": return Muslim;
                case "christian": return Christian;
                case "jewish": return Jewish;
                case "hindu": return Hindu;
                case "buddhist": return Buddhist;
                case "folk": return Folk;
                case "none": return None;
                default: return Other;
            }
        }
    }

    /// <summary>
    /// One province: its 1936 owner, its real name from the source data, and its rings in degrees.
    /// Rings are stored flat (lon, lat, lon, lat ...) because that is what the Unity mesh builder uploads.
    /// </summary>
    public sealed class ProvinceDefinition
    {
        public int Id;
        public byte NationId;
        public string Adm1Code;
        public string Name;         // English name from the source data
        public string NameArabic;   // the Arabic name from the source data (name_ar), falls back to Name
        public float CenterLon;
        public float CenterLat;
        public float MinLon;
        public float MinLat;
        public float MaxLon;
        public float MaxLat;
        public int[] RingStart;   // index into Points where each ring begins (in point pairs)
        public int[] RingLength;  // number of points in each ring
        public float[] Points;    // flat lon/lat pairs
        public double AreaDeg2;
        public byte Flags;
        public int Population;      // real people, split from the country total by the pipeline
        public byte[] Religion = new byte[ReligionSlot.Count];   // percent shares, 0 when the source has no data

        /// <summary>True when the pipeline had a religious breakdown for this province's country.</summary>
        public bool HasReligion
        {
            get
            {
                int total = 0;
                for (int i = 0; i < Religion.Length; i++) total += Religion[i];
                return total > 0;
            }
        }

        public const byte FlagCoastal = 1;

        /// <summary>True when this province touches open sea. Sea links and naval movement only start from a coast.</summary>
        public bool IsCoastal { get { return (Flags & FlagCoastal) != 0; } }

        public bool ContainsPoint(double lon, double lat)
        {
            if (lon < MinLon || lon > MaxLon || lat < MinLat || lat > MaxLat) return false;
            bool inside = false;
            for (int r = 0; r < RingStart.Length; r++)
            {
                int start = RingStart[r] * 2;
                int count = RingLength[r];
                if (count < 3) continue;
                for (int i = 0, j = count - 1; i < count; j = i++)
                {
                    double xi = Points[start + i * 2], yi = Points[start + i * 2 + 1];
                    double xj = Points[start + j * 2], yj = Points[start + j * 2 + 1];
                    if (((yi > lat) != (yj > lat)) &&
                        (lon < (xj - xi) * (lat - yi) / (yj - yi) + xi))
                    {
                        inside = !inside;
                    }
                }
            }
            return inside;
        }

        public double DistanceSquaredToCenter(double lon, double lat)
        {
            double dx = lon - CenterLon;
            double dy = lat - CenterLat;
            return dx * dx + dy * dy;
        }
    }
}
