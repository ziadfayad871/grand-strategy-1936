using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M31: the real blocs exist as entities in both eras, members cannot fight each other, and an attack
    /// on one member brings the bloc in.</summary>
    public class M31_AllianceTests
    {
        private static Simulation Modern(ulong seed)
        {
            ProvinceMap map = ProvinceMap.Load(RepoPaths.ModernMapFile);
            return Simulation.CreateNew(map, seed, new SimulationConfig(), SimFixture.NationByTag(map, "EGY"));
        }

        [Fact]
        public void The1936WorldCarriesItsOwnBlocs()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 161);
            WorldState world = simulation.World;
            Assert.True(world.Alliances.Count >= 4, "blocs in 1936: " + world.Alliances.Count);
            Alliance axis = null;
            for (int i = 0; i < world.Alliances.Count; i++)
                if (world.Alliances[i].NameArabic == "المحور") axis = world.Alliances[i];
            Assert.NotNull(axis);
            Assert.Contains(SimFixture.NationByTag(simulation.Map, "DEU"), axis.Members);
            Assert.Contains(SimFixture.NationByTag(simulation.Map, "ITA"), axis.Members);
        }

        [Fact]
        public void TheModernWorldCarriesNatoAndTheRussianBloc()
        {
            Simulation simulation = Modern(162);
            WorldState world = simulation.World;
            Alliance nato = null, csto = null;
            for (int i = 0; i < world.Alliances.Count; i++)
            {
                if (world.Alliances[i].NameArabic == "الناتو") nato = world.Alliances[i];
                if (world.Alliances[i].NameArabic == "منظمة معاهدة الأمن الجماعي") csto = world.Alliances[i];
            }
            Assert.NotNull(nato);
            Assert.NotNull(csto);
            Assert.True(nato.Members.Count >= 25, "NATO members on this map: " + nato.Members.Count);
            Assert.Contains(SimFixture.NationByTag(simulation.Map, "USA"), nato.Members);
            Assert.Contains(SimFixture.NationByTag(simulation.Map, "DEU"), nato.Members);
            Assert.Contains(SimFixture.NationByTag(simulation.Map, "RUS"), csto.Members);
            // no nation sits in two blocs at once
            for (int i = 0; i < nato.Members.Count; i++)
                Assert.False(csto.Contains(nato.Members[i]), "a nation cannot be in NATO and the CSTO");
        }

        [Fact]
        public void YouCannotDeclareWarOnYourOwnAlliance()
        {
            Simulation simulation = Modern(163);
            WorldState world = simulation.World;
            byte usa = SimFixture.NationByTag(simulation.Map, "USA");
            byte canada = SimFixture.NationByTag(simulation.Map, "CAN");

            CommandResult result = simulation.Apply(new SimCommand(CommandType.DeclareWar, usa, world.Tick, canada));

            Assert.Equal(CommandOutcome.RejectedNotAllowed, result.Outcome);
            Assert.False(world.Nation(usa).IsAtWarWith(canada));
        }

        [Fact]
        public void AnAttackOnOneMemberBringsTheBlocIn()
        {
            Simulation simulation = Modern(164);
            WorldState world = simulation.World;
            byte usa = SimFixture.NationByTag(simulation.Map, "USA");
            byte canada = SimFixture.NationByTag(simulation.Map, "CAN");
            byte russia = SimFixture.NationByTag(simulation.Map, "RUS");

            CommandResult result = simulation.Apply(new SimCommand(CommandType.DeclareWar, russia, world.Tick, canada));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.True(world.Nation(canada).IsAtWarWith(russia));
            Assert.True(world.Nation(usa).IsAtWarWith(russia), "the rest of NATO joins the war");
        }

        [Fact]
        public void TheBlocsComeBackFromTheSameTableOnLoad()
        {
            Simulation simulation = Modern(165);
            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);

            Alliance nato = null;
            for (int i = 0; i < loaded.Alliances.Count; i++)
                if (loaded.Alliances[i].NameArabic == "الناتو") nato = loaded.Alliances[i];
            Assert.NotNull(nato);
            Assert.Contains(SimFixture.NationByTag(simulation.Map, "USA"), nato.Members);
        }
    }
}
