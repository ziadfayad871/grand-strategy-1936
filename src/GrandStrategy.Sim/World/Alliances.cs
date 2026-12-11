using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Map;

namespace GrandStrategy.Sim.World
{
    /// <summary>One alliance bloc: a name and the nations in it.</summary>
    public sealed class Alliance
    {
        public int Id;
        public string NameArabic;
        public List<byte> Members = new List<byte>();

        public bool Contains(byte nation) { return Members.Contains(nation); }
    }

    /// <summary>
    /// The real blocs of each era, as alliance entities rather than labels: members cannot declare war on each
    /// other, and an attack on one member brings the rest of the bloc into the war. Membership is fixed at world
    /// creation from the table for the map's era, so a save reloads the same blocs.
    ///
    /// The tables follow the historical record for 1936 (the Rome-Berlin Axis and the Anti-Comintern Pact were
    /// signed that year, the Little Entente and Balkan Entente existed, the USSR led the Comintern) and the
    /// present-day record for 2026 (NATO, the CSTO, the SCO, AUKUS). Members are named by the tags the map uses,
    /// and any tag the map does not carry is dropped rather than invented.
    /// </summary>
    public static class Alliances
    {
        private static readonly string[][] Blocs1936 =
        {
            new[] { "المحور", "DEU", "ITA" },
            new[] { "الحلف المناهض للكومنترن", "DEU", "JAP" },
            new[] { "الكومنترن", "SUN", "MNG" },
            new[] { "الوفاق الصغير", "CZS", "YUG", "ROM" },
            new[] { "حلف البلقان", "YUG", "ROM", "GRC", "TUR" },
            new[] { "الوفاق البريطاني الفرنسي", "GBR", "FRA" }
        };

        private static readonly string[][] Blocs2026 =
        {
            new[] { "الناتو", "USA", "CAN", "GBR", "FRA", "DEU", "ITA", "ESP", "POL", "NLD", "BEL", "DNK", "NOR",
                    "PRT", "GRC", "TUR", "CZE", "SVK", "HUN", "ROU", "BGR", "EST", "LVA", "LTU", "SVN", "HRV",
                    "ALB", "MNE", "MKD", "ISL", "LUX", "FIN", "SWE" },
            new[] { "منظمة معاهدة الأمن الجماعي", "RUS", "BLR", "ARM", "KAZ", "KGZ", "TJK" },
            new[] { "منظمة شانغهاي للتعاون", "CHN", "RUS", "IND", "PAK", "IRN", "KAZ", "KGZ", "TJK", "UZB" },
            new[] { "أوكوس", "USA", "GBR", "AUS" }
        };

        /// <summary>Builds the blocs for this map, dropping any member the map does not carry and any bloc left
        /// with fewer than two members.</summary>
        public static List<Alliance> Build(ProvinceMap map)
        {
            List<Alliance> result = new List<Alliance>();
            string[][] table = Is1936(map) ? Blocs1936 : Blocs2026;
            for (int i = 0; i < table.Length; i++)
            {
                string[] row = table[i];
                Alliance alliance = new Alliance { Id = result.Count + 1, NameArabic = row[0] };
                for (int m = 1; m < row.Length; m++)
                {
                    int id = map.FindNationByTag(row[m]);
                    if (id <= 0) continue;
                    byte nation = (byte)id;
                    if (!alliance.Members.Contains(nation)) alliance.Members.Add(nation);
                }
                if (alliance.Members.Count >= 2) result.Add(alliance);
            }
            return result;
        }

        private static bool Is1936(ProvinceMap map)
        {
            return !string.IsNullOrEmpty(map.Era) && map.Era.IndexOf("1936", StringComparison.Ordinal) >= 0;
        }
    }
}
