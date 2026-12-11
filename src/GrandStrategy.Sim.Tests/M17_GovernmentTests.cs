using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Persistence;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M17: the form of government is a paid decision with consequences, and it survives a save.</summary>
    public class M17_GovernmentTests
    {
        private static CommandResult Set(Simulation simulation, byte actor, int kind)
        {
            return simulation.Apply(new SimCommand(CommandType.SetGovernment, actor, simulation.World.Tick, 0, -1, -1, kind));
        }

        [Fact]
        public void ChangingTheFormCostsTreasuryAndShakesStability()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 31);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState nation = world.Nation(player);
            nation.Treasury = 500;
            nation.Stability = 70;

            CommandResult result = Set(simulation, player, (int)Government.Republic);

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(Government.Republic, nation.Government);
            Assert.Equal(500 - Governments.ChangeCost, nation.Treasury);
            Assert.Equal(70 - Governments.ChangeStabilityHit, nation.Stability);
        }

        [Fact]
        public void AFormTheCountryCannotPayForIsRefused()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 32);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState nation = world.Nation(player);
            nation.Treasury = Governments.ChangeCost - 1;

            CommandResult result = Set(simulation, player, (int)Government.Dictatorship);

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Equal(Government.Monarchy, nation.Government);
        }

        [Fact]
        public void ADictatorshipCollectsMoreTaxThanAMonarchy()
        {
            Assert.True(Governments.TaxMultiplier(Government.Dictatorship) >
                        Governments.TaxMultiplier(Government.Monarchy));
            Assert.True(Governments.TaxMultiplier(Government.Monarchy) >
                        Governments.TaxMultiplier(Government.Theocracy));
        }

        [Fact]
        public void TheFormOfGovernmentSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 33);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            world.Nation(player).Treasury = 500;
            Assert.Equal(CommandOutcome.Accepted, Set(simulation, player, (int)Government.Theocracy).Outcome);

            byte[] bytes = SaveCodec.Write(simulation);
            WorldState loaded = SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Equal(Government.Theocracy, loaded.Nation(player).Government);
        }

        [Fact]
        public void ARepublicGainsStabilityOnItsOwn()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 34);
            WorldState world = simulation.World;
            byte player = world.PlayerNation;
            NationState nation = world.Nation(player);
            nation.Treasury = 500;
            nation.Stability = 50;
            Assert.Equal(CommandOutcome.Accepted, Set(simulation, player, (int)Government.Republic).Outcome);
            int afterChange = nation.Stability;

            simulation.AdvanceTo(simulation.World.Tick + 24, false);   // one in-game day, so one monthly check

            Assert.True(nation.Stability >= afterChange, "a republic should not lose stability by itself");
        }
    }
}
