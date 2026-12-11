using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Map;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// A province's Arabic name must not read as a different country's name: Natural Earth gives Soria in Spain the
    /// Arabic "سوريا" and Georgia in the United States "جورجيا", which looks like the panel is showing the wrong
    /// province. The pipeline disambiguates those names; this test holds it to that.
    /// </summary>
    public class M12_ProvinceNameTests
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.ModernMapFile));

        private static ProvinceMap Map { get { return Loaded.Value; } }

        [Fact]
        public void NoProvinceIsNamedAfterAnotherCountry()
        {
            Dictionary<string, string> tagByArabicName = new Dictionary<string, string>(StringComparer.Ordinal);
            for (int i = 0; i < Map.Nations.Length; i++)
            {
                NationDefinition nation = Map.Nations[i];
                if (string.IsNullOrEmpty(nation.NameArabic)) continue;
                if (!tagByArabicName.ContainsKey(nation.NameArabic)) tagByArabicName[nation.NameArabic] = nation.Tag;
            }

            List<string> offenders = new List<string>();
            for (int i = 0; i < Map.Provinces.Length; i++)
            {
                ProvinceDefinition province = Map.Provinces[i];
                if (string.IsNullOrEmpty(province.NameArabic)) continue;
                string tag;
                if (!tagByArabicName.TryGetValue(province.NameArabic, out tag)) continue;
                NationDefinition owner = Map.Nations[province.NationId];
                if (string.Equals(owner.Tag, tag, StringComparison.OrdinalIgnoreCase)) continue;
                offenders.Add(province.NameArabic + " in " + owner.Tag + " (" + province.Adm1Code + ")");
                if (offenders.Count >= 5) break;
            }
            Assert.Empty(offenders);
        }

        [Fact]
        public void KnownProvincesCarryTheNameOfTheGroundTheySitOn()
        {
            NationDefinition egypt = FindNation("EGY");
            Assert.NotNull(egypt);
            bool foundSinai = false;
            int egyptian = 0;
            for (int i = 0; i < Map.Provinces.Length; i++)
            {
                ProvinceDefinition province = Map.Provinces[i];
                if (province.NationId != egypt.Id) continue;
                egyptian++;
                if (province.NameArabic != null && province.NameArabic.Contains("\u0633\u064a\u0646\u0627\u0621")) foundSinai = true;
            }
            Assert.True(egyptian > 10, "Egypt should hold more than ten provinces, got " + egyptian);
            Assert.True(foundSinai, "expected a Sinai province among Egypt's provinces");

            NationDefinition slovenia = FindNation("SVN");
            Assert.NotNull(slovenia);
            for (int i = 0; i < Map.Provinces.Length; i++)
            {
                ProvinceDefinition province = Map.Provinces[i];
                if (province.NationId != slovenia.Id) continue;
                Assert.StartsWith("SVN-", province.Adm1Code);
                break;
            }
        }

        private static NationDefinition FindNation(string tag)
        {
            for (int i = 0; i < Map.Nations.Length; i++)
                if (string.Equals(Map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return Map.Nations[i];
            return null;
        }
    }
}
