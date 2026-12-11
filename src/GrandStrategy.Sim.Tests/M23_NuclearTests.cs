using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M23: a nuclear programme needs industry behind it, every step costs money, the warhead is spent
    /// by one strike, and the strike leaves a province changed and the world angry.</summary>
    public class M23_NuclearTests
    {
        private static Simulation Armed(ulong seed, out NationState player, out NationState enemy)
        {
            Simulation simulation = SimFixture.NewSimulation(seed: seed);
            WorldState world = simulation.World;
            player = world.Nation(world.PlayerNation);
            enemy = null;
            for (int i = 1; i < world.Nations.Length && enemy == null; i++)
                if (i != player.Id && !world.Nations[i].IsDefeated) enemy = world.Nations[i];
            Assert.NotNull(enemy);
            player.Treasury = 5000;
            return simulation;
        }

        private static void GiveFactories(Simulation simulation, NationState player, int count)
        {
            int given = 0;
            for (int i = 0; i < simulation.World.Provinces.Length && given < count; i++)
            {
                ProvinceState province = simulation.World.Provinces[i];
                if (province.Controller != player.Id) continue;
                province.Building = (byte)BuildingKind.CivilianFactory;
                province.BuildProgress = 100;
                given++;
            }
            Assert.True(given == count, "the player needs " + count + " provinces to place factories in");
        }

        [Fact]
        public void WithoutFactoriesTheProgrammeCannotStart()
        {
            NationState player, enemy;
            Simulation simulation = Armed(81, out player, out enemy);
            CommandResult result = simulation.Apply(new SimCommand(CommandType.FundNuclearProgramme, player.Id, simulation.World.Tick));

            Assert.Equal(CommandOutcome.RejectedNotAllowed, result.Outcome);
            Assert.Equal(0, player.NuclearProgress);
            Assert.Equal(5000, player.Treasury);
        }

        [Fact]
        public void EachStepCostsMoneyAndTheLastStepMakesAWarhead()
        {
            NationState player, enemy;
            Simulation simulation = Armed(82, out player, out enemy);
            GiveFactories(simulation, player, Nuclear.RequiredFactories);

            int steps = 0;
            while (!player.HasWarhead && steps < 40)
            {
                CommandResult step = simulation.Apply(new SimCommand(CommandType.FundNuclearProgramme, player.Id, simulation.World.Tick));
                Assert.Equal(CommandOutcome.Accepted, step.Outcome);
                steps++;
            }

            Assert.True(player.HasWarhead, "enough funded steps make a warhead");
            Assert.Equal(5000 - steps * Nuclear.FundCost, player.Treasury);
            Assert.Equal(Nuclear.ReadyAt, player.NuclearProgress);
        }

        [Fact]
        public void TheProgrammeStopsWhenTheTreasuryRunsOut()
        {
            NationState player, enemy;
            Simulation simulation = Armed(83, out player, out enemy);
            GiveFactories(simulation, player, Nuclear.RequiredFactories);
            player.Treasury = Nuclear.FundCost - 1;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.FundNuclearProgramme, player.Id, simulation.World.Tick));

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Equal(0, player.NuclearProgress);
        }

        [Fact]
        public void AStrikeNeedsAWarAndAWarhead()
        {
            NationState player, enemy;
            Simulation simulation = Armed(84, out player, out enemy);
            int target = -1;
            for (int i = 0; i < simulation.World.Provinces.Length && target < 0; i++)
                if (simulation.World.Provinces[i].Controller == enemy.Id) target = i;
            Assert.True(target >= 0);

            CommandResult noWarhead = simulation.Apply(new SimCommand(CommandType.NuclearStrike, player.Id,
                simulation.World.Tick, 0, target));
            Assert.Equal(CommandOutcome.RejectedNotAllowed, noWarhead.Outcome);

            player.HasWarhead = true;
            CommandResult noWar = simulation.Apply(new SimCommand(CommandType.NuclearStrike, player.Id,
                simulation.World.Tick, 0, target));
            Assert.Equal(CommandOutcome.RejectedNotAtWar, noWar.Outcome);
            Assert.True(player.HasWarhead, "a refused strike does not spend the warhead");
        }

        [Fact]
        public void TheStrikeChangesTheProvinceAndTheWorldRemembersIt()
        {
            NationState player, enemy;
            Simulation simulation = Armed(85, out player, out enemy);
            WorldState world = simulation.World;
            int target = -1;
            for (int i = 0; i < world.Provinces.Length && target < 0; i++)
                if (world.Provinces[i].Controller == enemy.Id) target = i;
            ProvinceState province = world.Provinces[target];
            province.Building = (byte)BuildingKind.Farm;
            province.BuildProgress = 100;
            province.Fortification = 4;
            province.Population = 1000;
            province.Unrest = 10;
            player.HasWarhead = true;
            simulation.Apply(new SimCommand(CommandType.DeclareWar, player.Id, world.Tick, enemy.Id));
            int stability = enemy.Stability;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.NuclearStrike, player.Id,
                world.Tick, 0, target));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(0, province.Building);
            Assert.Equal(0, province.Fortification);
            Assert.Equal(500, province.Population);
            Assert.Equal(60, province.Unrest);
            Assert.False(player.HasWarhead, "the warhead is spent");
            Assert.Equal(255, enemy.Grievances[player.Id]);
            Assert.True(enemy.Stability < stability);
            bool logged = false;
            for (int i = 0; i < world.Events.Count; i++)
                if (world.Events[i].Type == GrandStrategy.Sim.Events.EventType.NuclearStrike) logged = true;
            Assert.True(logged, "the strike is in the log");
        }

        [Fact]
        public void TheProgrammeSurvivesASave()
        {
            NationState player, enemy;
            Simulation simulation = Armed(86, out player, out enemy);
            GiveFactories(simulation, player, Nuclear.RequiredFactories);
            player.NuclearProgress = 64;

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Equal(64, loaded.Nation(player.Id).NuclearProgress);
        }
    }
}
