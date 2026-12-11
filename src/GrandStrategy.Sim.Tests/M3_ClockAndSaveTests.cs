using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M3: pause, speed control, auto-pause on important events, and saving anywhere.</summary>
    public class M3_ClockAndSaveTests
    {
        [Fact]
        public void PauseAndResume_AreCommandsThatEmitEvents()
        {
            Simulation simulation = SimFixture.NewSimulation();
            byte player = simulation.World.PlayerNation;

            Assert.True(simulation.Apply(new SimCommand(CommandType.PauseClock, player, 0)).Accepted);
            Assert.True(simulation.World.Paused);
            Assert.True(simulation.Apply(new SimCommand(CommandType.ResumeClock, player, 0)).Accepted);
            Assert.False(simulation.World.Paused);

            Assert.Single(simulation.World.Events.OfType(EventType.ClockPaused));
            Assert.Single(simulation.World.Events.OfType(EventType.ClockResumed));
        }

        [Fact]
        public void Speed_IsBoundedBetweenOneAndFive()
        {
            Simulation simulation = SimFixture.NewSimulation();
            byte player = simulation.World.PlayerNation;
            Assert.True(simulation.Apply(new SimCommand(CommandType.SetSpeed, player, 0, 0, -1, -1, 4)).Accepted);
            Assert.Equal(4, simulation.World.Speed);
            Assert.False(simulation.Apply(new SimCommand(CommandType.SetSpeed, player, 0, 0, -1, -1, 9)).Accepted);
        }

        [Fact]
        public void WarDeclaredOnThePlayer_AutoPausesTheClock()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            byte enemy = 0;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                if (i == player) continue;
                enemy = (byte)i;
                break;
            }

            long tickAtWar = world.Tick;
            Assert.True(simulation.Apply(new SimCommand(CommandType.DeclareWar, enemy, world.Tick, player)).Accepted);
            Assert.True(world.Paused, "a war declared on the player must stop the clock before time moves");

            int simulated = simulation.AdvanceTo(tickAtWar + 48);
            Assert.Equal(0, simulated);
            Assert.Equal(tickAtWar, world.Tick);

            Assert.True(simulation.Apply(new SimCommand(CommandType.ResumeClock, player, 0)).Accepted);
            Assert.True(simulation.AdvanceTo(tickAtWar + 48) > 0, "resuming the clock lets time move again");
        }

        [Fact]
        public void SavingAnywhere_RestoresTheSameFuture()
        {
            SimulationConfig config = new SimulationConfig();
            Simulation original = Simulation.CreateNew(SimFixture.Map, 99, config, 1);
            original.AdvanceTo(600, false);

            byte[] save = original.Save();
            Simulation restored = Simulation.Load(save, SimFixture.Map, new SimulationConfig());

            original.AdvanceTo(900, false);
            restored.AdvanceTo(900, false);

            Assert.Equal(original.Save(), restored.Save());
            Assert.Equal(900, restored.World.Tick);
        }

        [Fact]
        public void TheClockAdvancesByGameTimeOnly_NotByWallClock()
        {
            Simulation first = SimFixture.NewSimulation(seed: 5);
            Simulation second = SimFixture.NewSimulation(seed: 5);
            first.AdvanceTo(240, false);
            System.Threading.Thread.Sleep(20);
            second.AdvanceTo(240, false);
            Assert.Equal(first.Save(), second.Save());
        }
    }
}
