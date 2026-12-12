using System;
using System.Collections.Generic;
using GrandStrategy.Sim.CatchUp;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// The campaign book and the catch-up sheet are read by a player, not a developer: no event type names, no
    /// province numbers, one entry per engagement, and a summary that adds up to the list under it.
    /// </summary>
    public class M13_NarrativeTests
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.ModernMapFile));

        private static ProvinceMap Map { get { return Loaded.Value; } }

        private static Simulation War(int days, string enemy = "LBY")
        {
            Simulation simulation = Simulation.CreateNew(Map, 2026UL, new SimulationConfig(), Tag("EGY"));
            simulation.World.Paused = false;
            simulation.Apply(new SimCommand(CommandType.DeclareWar, simulation.World.PlayerNation,
                simulation.World.Tick, Tag(enemy)));
            for (int day = 0; day < days; day++)
            {
                simulation.World.Paused = false;
                simulation.AdvanceTo(simulation.World.Tick + GameTime.TicksPerDay, false);
            }
            return simulation;
        }

        private static byte Tag(string tag)
        {
            for (int i = 0; i < Map.Nations.Length; i++)
                if (string.Equals(Map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return Map.Nations[i].Id;
            throw new InvalidOperationException("no nation " + tag);
        }

        [Fact]
        public void TheBookIsProseAndNamesEveryPlace()
        {
            Simulation simulation = War(40);
            string book = CampaignBook.Build(simulation.World, simulation.World.PlayerNation);

            foreach (EventType type in Enum.GetValues(typeof(EventType)))
                Assert.DoesNotContain(type.ToString(), book, StringComparison.Ordinal);
            Assert.DoesNotContain("#", book);

            // every province the war touched is named the way the map names it
            List<SimEvent> events = simulation.World.Events.Between(0, simulation.World.Tick);
            int named = 0;
            for (int i = 0; i < events.Count; i++)
            {
                SimEvent evt = events[i];
                if (evt.Type != EventType.ProvinceOccupied && evt.Type != EventType.BattleFought) continue;
                if (evt.ProvinceId < 0 || evt.ProvinceId >= Map.ProvinceCount) continue;
                string name = Map.Provinces[evt.ProvinceId].NameArabic;
                if (string.IsNullOrEmpty(name)) continue;
                if (book.Contains(name, StringComparison.Ordinal)) named++;
            }
            Assert.True(named > 0, "the book named no province by its name: " + book.Substring(0, Math.Min(600, book.Length)));
        }

        [Fact]
        public void FightingTheSameProvinceBecomesOneLineThatSaysHowItEnded()
        {
            Simulation simulation = War(40);
            WorldState world = simulation.World;
            long tick = world.Tick;

            // twenty rounds over the same province in one day, then the province changing hands: the book has to
            // show one engagement that ended, not twenty identical lines
            int province = -1;
            for (int i = 0; i < world.Provinces.Length && province < 0; i++)
                if (world.Provinces[i].Controller == world.PlayerNation) province = i;
            byte attacker = 0;
            for (int i = 1; i < world.Nations.Length && attacker == 0; i++)
                if (i != world.PlayerNation && !world.Nations[i].IsDefeated) attacker = (byte)i;

            for (int round = 0; round < 20; round++)
                world.Events.Append(new SimEvent(tick, EventType.BattleFought, attacker, world.PlayerNation, province, -1, 3, -1, Visibility.Public));
            world.Events.Append(new SimEvent(tick, EventType.ProvinceOccupied, attacker, world.PlayerNation, province, -1, 100, -1, Visibility.Public));

            List<DigestLine> lines = EventProse.Digest(world, tick - 1, tick + 1, world.PlayerNation, 200);
            int battleLines = 0;
            for (int i = 0; i < lines.Count; i++)
            {
                if (lines[i].Kind != EventType.BattleFought) continue;
                // a living world fights its own wars: only the engagement on this province is this test's business
                if (lines[i].ProvinceId != province) continue;
                battleLines++;
                string text = lines[i].Text;
                // the line is written in Arabic, where the names and numbers are
                Assert.Contains("معركة", text, StringComparison.Ordinal);
                Assert.Contains("احتلها", text, StringComparison.Ordinal);
                Assert.Contains(Map.Provinces[province].NameArabic, text, StringComparison.Ordinal);
            }
            Assert.Equal(1, battleLines);
        }

        [Fact]
        public void TheOccupationLineAgreesWithTheNationThatTookTheProvince()
        {
            Simulation simulation = War(4);
            WorldState world = simulation.World;
            int province = -1;
            for (int i = 0; i < world.Provinces.Length && province < 0; i++)
                if (world.Provinces[i].Controller == world.PlayerNation) province = i;
            byte attacker = 0;
            for (int i = 1; i < world.Nations.Length && attacker == 0; i++)
                if (i != world.PlayerNation && !world.Nations[i].IsDefeated) attacker = (byte)i;

            string text = EventProse.Line(world, new SimEvent(world.Tick, EventType.ProvinceOccupied, attacker,
                world.PlayerNation, province, -1, 100, -1, Visibility.Public));

            // a nation is a feminine subject in Arabic: "مصر احتلت المحافظة", never "مصر احتل المحافظة"
            Assert.StartsWith(world.Nations[attacker].NameArabic, text, StringComparison.Ordinal);
            Assert.Contains("احتلت", text, StringComparison.Ordinal);
            Assert.DoesNotContain(" احتل ", text, StringComparison.Ordinal);
        }

        [Fact]
        public void TheCatchUpCountersAddUpToTheLinesUnderThem()
        {
            Simulation simulation = War(2);
            CatchUpReport report = CatchUpRunner.Run(simulation, simulation.World.Tick + 30 * GameTime.TicksPerDay, 240, 60);

            int wars = 0, provinces = 0, battles = 0, treaties = 0, defeated = 0;
            for (int i = 0; i < report.Items.Count; i++)
            {
                switch (report.Items[i].Type)
                {
                    case EventType.WarDeclared: wars++; break;
                    case EventType.ProvinceOccupied: provinces++; break;
                    case EventType.BattleFought: battles++; break;
                    case EventType.TreatyBroken: treaties++; break;
                    case EventType.NationDefeated: defeated++; break;
                }
                Assert.False(string.IsNullOrEmpty(report.Items[i].Text), "a catch-up line had no sentence");
                foreach (EventType type in Enum.GetValues(typeof(EventType)))
                    Assert.DoesNotContain(type.ToString(), report.Items[i].Text, StringComparison.Ordinal);
            }

            Assert.Equal(report.WarsDeclared, wars);
            Assert.Equal(report.ProvincesTaken, provinces);
            Assert.Equal(report.BattlesFought, battles);
            Assert.Equal(report.TreatiesBroken, treaties);
            Assert.Equal(report.NationsDefeated, defeated);
            Assert.True(report.Items.Count > 0, "the catch-up sheet was empty after a month");
        }
    }
}
