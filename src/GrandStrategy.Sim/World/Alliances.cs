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
        /// <summary>The bloc's own mark, shown on the alliance screen and beside the members' chips.</summary>
        public string Emblem;
        /// <summary>The member whose flag stands for the bloc on screen: the one the bloc is built around.</summary>
        public string LeadTag;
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
            new[] { "المحور", "⚔", "DEU", "DEU", "ITA" },
            new[] { "الحلف المناهض للكومنترن", "🜲", "DEU", "DEU", "JAP" },
            new[] { "الكومنترن", "☭", "SUN", "SUN", "MNG" },
            new[] { "الوفاق الصغير", "🕊", "CZS", "CZS", "YUG", "ROM" },
            new[] { "حلف البلقان", "⛰", "YUG", "YUG", "ROM", "GRC", "TUR" },
            new[] { "الوفاق البريطاني الفرنسي", "🌐", "GBR", "GBR", "FRA" }
        };

        private static readonly string[][] Blocs2026 =
        {
            new[] { "الناتو", "🛡", "USA", "USA", "CAN", "GBR", "FRA", "DEU", "ITA", "ESP", "POL", "NLD", "BEL", "DNK", "NOR",
                    "PRT", "GRC", "TUR", "CZE", "SVK", "HUN", "ROU", "BGR", "EST", "LVA", "LTU", "SVN", "HRV",
                    "ALB", "MNE", "MKD", "ISL", "LUX", "FIN", "SWE" },
            new[] { "منظمة معاهدة الأمن الجماعي", "★", "RUS", "RUS", "BLR", "ARM", "KAZ", "KGZ", "TJK" },
            new[] { "منظمة شانغهاي للتعاون", "🐉", "CHN", "CHN", "RUS", "IND", "PAK", "IRN", "KAZ", "KGZ", "TJK", "UZB" },
            new[] { "أوكوس", "⚓", "USA", "USA", "GBR", "AUS" }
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
                Alliance alliance = new Alliance { Id = result.Count + 1, NameArabic = row[0], Emblem = row[1], LeadTag = row[2] };
                for (int m = 3; m < row.Length; m++)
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

        /// <summary>How strong a bloc is: the ground its members hold plus the armies they field. Read from the
        /// world every time, so a member losing provinces weakens the bloc the same day.</summary>
        public static int Power(WorldState world, Alliance alliance)
        {
            if (alliance == null) return 0;
            int power = 0;
            for (int i = 0; i < alliance.Members.Count; i++)
            {
                NationState member = world.Nation(alliance.Members[i]);
                if (member == null || member.IsDefeated) continue;
                power += world.CountControlledBy(member.Id) * 3;
                List<Army> armies = world.ArmiesOf(member.Id);
                for (int a = 0; a < armies.Count; a++) power += armies[a].Strength;
            }
            return power;
        }

        /// <summary>Five levels, from a pact on paper to a superpower bloc. The thresholds are design values and
        /// live in docs/balance.md.</summary>
        public static int Level(int power)
        {
            if (power >= 1200) return 5;
            if (power >= 600) return 4;
            if (power >= 250) return 3;
            if (power >= 90) return 2;
            return 1;
        }

        private static bool Is1936(ProvinceMap map)
        {
            return !string.IsNullOrEmpty(map.Era) && map.Era.IndexOf("1936", StringComparison.Ordinal) >= 0;
        }
    }
}
