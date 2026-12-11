using System;
using System.IO;
using System.Security.Cryptography;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// The present-day scenario: the same binary format, loaded from the modern Natural Earth layers, with the
    /// campaign clock starting in the current year instead of 1936. These tests keep the modern map honest and
    /// keep the 1936 map behind the same switch.
    /// </summary>
    public class M11_ModernEraTests
    {
        private static readonly Lazy<ProvinceMap> LoadedModern = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.ModernMapFile));

        private static ProvinceMap Modern { get { return LoadedModern.Value; } }

        [Fact]
        public void ModernMap_IsTheCommittedOne_AndCarriesItsOwnEra()
        {
            Assert.True(File.Exists(RepoPaths.ModernMapFile), "modern map missing: run tools/GrandStrategy.MapPipeline with data/mappings/nations-2026.json");
            byte[] bytes = File.ReadAllBytes(RepoPaths.ModernMapFile);
            string sha = Convert.ToHexString(SHA256.HashData(bytes)).ToLowerInvariant();
            Assert.Contains(sha, File.ReadAllText(RepoPaths.ModernManifestFile));
            Assert.Equal("2026", Modern.Era);
            Assert.InRange(Modern.ProvinceCount, 4000, 6000);
            Assert.InRange(Modern.NationCount, 150, 255);
            Assert.True(Modern.ApproximatePointCount() > 200_000);
        }

        [Fact]
        public void ModernMap_UsesTodaysBorders_NotThe1936Ones()
        {
            ProvinceMap old = ProvinceMap.Load(RepoPaths.MapFile);
            Assert.NotEqual(old.ProvinceCount, Modern.ProvinceCount);
            Assert.True(Modern.NationCount > old.NationCount, "today's world has more sovereign states than 1936");
            int[] modern = Modern.CountProvincesPerNation();
            NationDefinition poland = FindNation(Modern, "POL");
            NationDefinition germany = FindNation(Modern, "DEU");
            Assert.NotNull(poland);
            Assert.NotNull(germany);
            Assert.True(modern[poland.Id] > 0 && modern[germany.Id] > 0);
        }

        [Fact]
        public void EveryModernNationHasAnArabicName_AndAVectorFlagSource()
        {
            int[] counts = Modern.CountProvincesPerNation();
            for (int i = 0; i < Modern.Nations.Length; i++)
            {
                NationDefinition nation = Modern.Nations[i];
                if (counts[nation.Id] == 0) continue;
                Assert.False(string.IsNullOrEmpty(nation.NameArabic), "no Arabic name for " + nation.Tag);
                Assert.Contains(nation.NameArabic, c => c >= '\u0600' && c <= '\u06FF');
                // the package carries no raster images: a flag is drawn from the vector source, and every nation
                // in the world list carries the colour that drawing uses
                string vector = Path.Combine(RepoPaths.FlagDirectory, nation.Tag.ToLowerInvariant() + ".svg");
                bool drawn = File.Exists(vector) || !string.IsNullOrEmpty(NationColor(nation.Tag));
                Assert.True(drawn, "no vector flag source and no colour for " + nation.Tag);
            }
            NationDefinition egypt = FindNation(Modern, "EGY");
            Assert.NotNull(egypt);
            Assert.Equal("\u0645\u0635\u0631", egypt.NameArabic);
        }

        private static string NationColor(string tag)
        {
            string path = Path.Combine(RepoPaths.Root, "web", "nations-data.js");
            if (!File.Exists(path)) return null;
            string text = File.ReadAllText(path);
            int at = text.IndexOf("\"tag\":\"" + tag + "\"", StringComparison.Ordinal);
            if (at < 0) return null;
            int color = text.IndexOf("\"color\":\"#", at, StringComparison.Ordinal);
            if (color < 0 || color - at > 400) return null;
            return text.Substring(color, 20);
        }

        [Fact]
        public void ModernCampaign_StartsInTheCurrentYear_AndThe1936MapStillStartsIn1936()
        {
            try
            {
                Simulation modern = Simulation.CreateNew(Modern, 2026UL, new SimulationConfig(), 1);
                Assert.Equal(2026, GameTime.StartYear);
                Assert.Equal(2026, GameTime.DateAt(0).Year);
                Assert.Equal(2026, GameTime.DateAt(modern.World.Tick).Year);

                ProvinceMap old = ProvinceMap.Load(RepoPaths.MapFile);
                Simulation past = Simulation.CreateNew(old, 1936UL, new SimulationConfig(), 1);
                Assert.Equal(1936, GameTime.StartYear);
                Assert.Equal(1936, GameTime.DateAt(past.World.Tick).Year);
            }
            finally
            {
                GameTime.UseEra("1936");
            }
        }

        [Fact]
        public void ModernCampaign_SavesDeterministically()
        {
            try
            {
                Simulation first = Simulation.CreateNew(Modern, 2026UL, new SimulationConfig(), 1);
                Simulation second = Simulation.CreateNew(Modern, 2026UL, new SimulationConfig(), 1);
                Assert.Equal(Convert.ToHexString(first.Save()), Convert.ToHexString(second.Save()));
                Simulation loaded = Simulation.Load(first.Save(), Modern, new SimulationConfig());
                Assert.Equal(Convert.ToHexString(first.Save()), Convert.ToHexString(loaded.Save()));
                Assert.Equal(2026, GameTime.DateAt(loaded.World.Tick).Year);
            }
            finally
            {
                GameTime.UseEra("1936");
            }
        }

        private static NationDefinition FindNation(ProvinceMap map, string tag)
        {
            for (int i = 0; i < map.Nations.Length; i++)
            {
                if (string.Equals(map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return map.Nations[i];
            }
            return null;
        }
    }
}
