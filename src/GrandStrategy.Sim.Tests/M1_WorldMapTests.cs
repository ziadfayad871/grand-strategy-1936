using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M1: the world map loads from the compact binary file, and a province can be selected.
    /// These are the tests the milestone is defined by.
    /// </summary>
    public class M1_WorldMapTests
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.MapFile));

        private static ProvinceMap Map { get { return Loaded.Value; } }

        [Fact]
        public void MapFile_Exists_AndIsTheCommittedOne()
        {
            Assert.True(File.Exists(RepoPaths.MapFile), "map file missing: run tools/GrandStrategy.MapPipeline");
            byte[] bytes = File.ReadAllBytes(RepoPaths.MapFile);
            string sha = Convert.ToHexString(SHA256.HashData(bytes)).ToLowerInvariant();
            string manifest = File.ReadAllText(RepoPaths.ManifestFile);
            Assert.Contains(sha, manifest);
            Assert.True(bytes.Length > 1_000_000, "a world map of five thousand provinces should be over a megabyte");
        }

        [Fact]
        public void EveryProvinceCarriesTheArabicNameFromTheSource()
        {
            int withArabic = 0, differs = 0;
            for (int i = 0; i < Map.Provinces.Length; i++)
            {
                string arabic = Map.Provinces[i].NameArabic;
                if (string.IsNullOrEmpty(arabic)) continue;
                withArabic++;
                if (arabic != Map.Provinces[i].Name) differs++;
                if (differs == 1) Assert.Contains(arabic, c => c >= '\u0600' && c <= '\u06FF');
            }
            Assert.Equal(Map.Provinces.Length, withArabic);
            Assert.True(differs > 1000, "expected real Arabic names from Natural Earth name_ar, got " + differs);
        }

        [Fact]
        public void Map_Loads_RoughlyFiveThousandRealProvinces()
        {
            Assert.InRange(Map.ProvinceCount, 4000, 6000);
            Assert.InRange(Map.NationCount, 60, 255);
            Assert.Equal("1936", Map.Era);
            Assert.True(Map.ApproximatePointCount() > 200_000, "province outlines are missing detail");
        }

        [Fact]
        public void Map_PassesStructuralValidation()
        {
            List<string> problems = Map.Validate();
            Assert.Empty(problems);
        }

        [Fact]
        public void Map_HasRealProvinceNames_AndEveryNationHasACapital()
        {
            Assert.Contains(Map.Provinces, p => p.Name == "Al Qahirah" || p.Name == "Cairo");
            Assert.Contains(Map.Provinces, p => p.Name == "Ile-de-France" || p.Name == "Île-de-France" || p.Name == "Paris");
            int[] owned = Map.CountProvincesPerNation();
            for (int i = 1; i < Map.NationCount; i++)
            {
                Assert.True(owned[i] > 0, "nation " + Map.Nations[i].Tag + " owns nothing");
                Assert.InRange(Map.Nations[i].CapitalProvince, 0, Map.ProvinceCount - 1);
            }
        }

        [Fact]
        public void Map_HasSymmetricalAdjacency_AndMostProvincesHaveNeighbours()
        {
            int isolated = 0;
            for (int i = 0; i < Map.ProvinceCount; i++)
            {
                int[] neighbours = Map.Neighbors(i);
                if (neighbours.Length == 0) isolated++;
                for (int k = 0; k < neighbours.Length; k++)
                    Assert.True(Map.AreAdjacent(neighbours[k], i), "adjacency must be symmetric: " + i + " <-> " + neighbours[k]);
            }
            Assert.True(isolated < Map.ProvinceCount / 10, "too many provinces with no neighbour: " + isolated);
        }

        [Fact]
        public void Tap_OnCairo_SelectsAnEgyptianProvince()
        {
            int province = Map.FindProvinceAt(31.235, 30.045);
            Assert.True(province >= 0, "a tap on Cairo must land on a province");
            Assert.Equal("EGY", Map.Nations[Map.Provinces[province].NationId].Tag);
        }

        [Fact]
        public void Tap_OnParis_SelectsAFrenchProvince_AndTap_OnTheAtlantic_SelectsNothing()
        {
            int paris = Map.FindProvinceAt(2.352, 48.857);
            Assert.True(paris >= 0);
            Assert.Equal("FRA", Map.Nations[Map.Provinces[paris].NationId].Tag);

            int atlantic = Map.FindProvinceAt(-30.0, 30.0);
            Assert.Equal(-1, atlantic);
        }

        [Fact]
        public void Tap_NearACoast_FallsBackToTheNearestProvince_WhenAToleranceIsGiven()
        {
            int exact = Map.FindProvinceAt(31.6, 31.0); // just off the Nile delta, in the sea
            int tolerant = Map.FindProvinceAt(31.6, 31.0, 1.0);
            Assert.True(exact == -1 || tolerant >= 0);
            Assert.True(tolerant >= 0, "with a tolerance a near miss should still select a province");
        }

        [Fact]
        public void SelectingAProvince_IsACommand_AndEmitsAVisibleEvent()
        {
            Simulation simulation = Simulation.CreateNew(Map, seed: 1936, config: new SimulationConfig(), playerNation: 1);
            int province = Map.FindProvinceAt(31.235, 30.045);
            byte player = simulation.World.PlayerNation;

            CommandResult result = simulation.Apply(SimCommand.Select(player, province, simulation.World.Tick));

            Assert.True(result.Accepted, result.Outcome.ToString());
            Assert.Equal(province, simulation.World.SelectedProvince);
            List<SimEvent> events = simulation.World.Events.OfType(EventType.ProvinceSelected);
            Assert.Single(events);
            Assert.Equal(province, events[0].ProvinceId);
            Assert.True(events[0].Visibility.IsVisibleTo(player));
            Assert.False(events[0].Visibility.IsVisibleTo((byte)(player == 1 ? 2 : 1)), "a selection is private to the player");
        }

        [Fact]
        public void SelectingAProvince_OutOfRange_IsRejected()
        {
            Simulation simulation = Simulation.CreateNew(Map, seed: 1936, config: new SimulationConfig(), playerNation: 1);
            CommandResult result = simulation.Apply(SimCommand.Select(simulation.World.PlayerNation, 999999, 0));
            Assert.False(result.Accepted);
            Assert.Equal(CommandOutcome.RejectedInvalidTarget, result.Outcome);
            Assert.Equal(-1, simulation.World.SelectedProvince);
        }

        [Fact]
        public void TheSameSeedBuildsTheSameWorld()
        {
            SimulationConfig config = new SimulationConfig();
            Simulation first = Simulation.CreateNew(Map, seed: 424242, config: config, playerNation: 1);
            Simulation second = Simulation.CreateNew(Map, seed: 424242, config: config, playerNation: 1);
            Assert.Equal(first.Save(), second.Save());
        }

        [Fact]
        public void AWorldSurvivesSaveAndLoad_ByteForByte()
        {
            Simulation simulation = Simulation.CreateNew(Map, seed: 7, config: new SimulationConfig(), playerNation: 1);
            byte[] save = simulation.Save();
            Simulation loaded = Simulation.Load(save, Map, new SimulationConfig());
            Assert.Equal(save, loaded.Save());
            Assert.Equal(simulation.World.Tick, loaded.World.Tick);
            Assert.Equal(simulation.World.Armies.Count, loaded.World.Armies.Count);
            Assert.Equal(simulation.World.Nations.Length, loaded.World.Nations.Length);
        }

        [Fact]
        public void NationsStartWithOneArmyAtTheirCapital()
        {
            Simulation simulation = Simulation.CreateNew(Map, seed: 11, config: new SimulationConfig(), playerNation: 1);
            for (int i = 1; i < simulation.World.Nations.Length; i++)
            {
                var nation = simulation.World.Nations[i];
                var armies = simulation.World.ArmiesOf(nation.Id);
                Assert.NotEmpty(armies);
                Assert.Equal(nation.CapitalProvince, armies[0].ProvinceId);
                Assert.True(armies[0].Strength > 0);
            }
        }
    }
}
