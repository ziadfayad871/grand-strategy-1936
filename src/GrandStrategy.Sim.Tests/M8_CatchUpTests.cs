using System.Linq;
using GrandStrategy.Sim.CatchUp;
using GrandStrategy.Sim.Engine;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M8: coming back after days away - the world simulates in chunks and reports what was missed.</summary>
    public class M8_CatchUpTests
    {
        [Fact]
        public void CatchUpRunsTheWholeGapInChunks()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 11);
            CatchUpReport report = CatchUpRunner.Run(simulation, 720, 240);

            Assert.Equal(0, report.FromTick);
            Assert.Equal(720, report.ToTick);
            Assert.Equal(3, report.Chunks);
            Assert.Equal(720, report.TicksSimulated);
            Assert.True(report.ElapsedMilliseconds >= 0);
        }

        [Fact]
        public void CatchUpLandsInTheSameStateAsRunningTheClockStraight()
        {
            Simulation chunked = SimFixture.NewSimulation(seed: 12);
            Simulation straight = SimFixture.NewSimulation(seed: 12);

            CatchUpReport report = CatchUpRunner.Run(chunked, 480, 120);
            straight.AdvanceTo(480, false);
            Assert.Equal(480, report.ToTick);

            // catch-up leaves a chunk marker in the event log on purpose, so the event logs differ;
            // everything that decides the future must not
            Assert.Equal(4, chunked.World.Events.OfType(GrandStrategy.Sim.Events.EventType.CatchUpChunk).Count());
            Assert.Equal(straight.World.Tick, chunked.World.Tick);
            Assert.Equal(straight.World.RngState, chunked.World.RngState);
            for (int i = 0; i < straight.World.Provinces.Length; i++)
            {
                Assert.Equal(straight.World.Provinces[i].Owner, chunked.World.Provinces[i].Owner);
                Assert.Equal(straight.World.Provinces[i].Controller, chunked.World.Provinces[i].Controller);
                Assert.Equal(straight.World.Provinces[i].Unrest, chunked.World.Provinces[i].Unrest);
            }
            for (int i = 1; i < straight.World.Nations.Length; i++)
            {
                Assert.Equal(straight.World.Nations[i].Treasury, chunked.World.Nations[i].Treasury);
                Assert.Equal(straight.World.Nations[i].Manpower, chunked.World.Nations[i].Manpower);
                Assert.Equal(straight.World.Nations[i].Stability, chunked.World.Nations[i].Stability);
            }
        }

        [Fact]
        public void AnEmptyGapDoesNothing()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 13);
            CatchUpReport report = CatchUpRunner.Run(simulation, 0, 240);
            Assert.Equal(0, report.Chunks);
            Assert.Equal(0, report.ToTick);
        }
    }
}
