using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M27: a demand on a person has a deadline. Silence is a refusal, and the war carries on.</summary>
    public class M27_DemandDeadlineTests
    {
        private static NationState Other(Simulation simulation, byte skip)
        {
            for (int i = 1; i < simulation.World.Nations.Length; i++)
                if (i != skip && !simulation.World.Nations[i].IsDefeated) return simulation.World.Nations[i];
            throw new InvalidOperationException("no other nation");
        }

        [Fact]
        public void ADemandIsGivenAMonthToAnswer()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 121);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState ai = Other(simulation, player.Id);
            ai.Treasury = 500;
            player.WarExhaustion = 90;
            simulation.Apply(new SimCommand(CommandType.DeclareWar, ai.Id, world.Tick, player.Id));
            int needed = world.CountControlledBy(player.Id) * Subjugation.ProvinceRatioPercent / 100;
            int give = 0;
            for (int i = 0; i < world.Provinces.Length && give < needed; i++)
            {
                if (world.Provinces[i].Controller == player.Id) continue;
                world.Provinces[i].Controller = ai.Id;
                give++;
            }

            Subjugation.Monthly(simulation);

            Assert.Equal(ai.Id, player.PendingDemandFrom);
            Assert.Equal(world.Tick + Subjugation.DemandWindowTicks, player.DemandExpiresTick);
        }

        [Fact]
        public void BeforeTheDeadlineTheDemandStillStands()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 122);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState ai = Other(simulation, player.Id);
            player.PendingDemandFrom = ai.Id;
            player.DemandExpiresTick = world.Tick + 100;

            Subjugation.ExpireDemands(simulation);

            Assert.Equal(ai.Id, player.PendingDemandFrom);
        }

        [Fact]
        public void SilenceIsARefusalAndTheWarCarriesOn()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 123);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState ai = Other(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.DeclareWar, ai.Id, world.Tick, player.Id));
            player.PendingDemandFrom = ai.Id;
            player.DemandExpiresTick = world.Tick + 10;
            byte before = ai.Grievances[player.Id];

            Subjugation.ExpireDemands(simulation);
            world.Tick += 20;
            Subjugation.ExpireDemands(simulation);

            Assert.Equal(Subjects.NoOverlord, player.PendingDemandFrom);
            Assert.Equal(0, player.DemandExpiresTick);
            Assert.Equal(SubjectKind.Independent, player.Subject);
            Assert.True(player.IsAtWarWith(ai.Id), "an unanswered demand does not end the war");
            Assert.True(ai.Grievances[player.Id] > before, "silence is remembered");
            bool logged = false;
            for (int i = 0; i < world.Events.Count; i++)
                if (world.Events[i].Type == EventType.SubmissionExpired) logged = true;
            Assert.True(logged, "the lapse is in the log");
        }

        [Fact]
        public void AnsweringInTimeClearsTheDeadline()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 124);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState ai = Other(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.DeclareWar, ai.Id, world.Tick, player.Id));
            player.PendingDemandFrom = ai.Id;
            player.DemandExpiresTick = world.Tick + 100;

            Assert.Equal(CommandOutcome.Accepted,
                simulation.Apply(new SimCommand(CommandType.RefuseSubmission, player.Id, world.Tick)).Outcome);

            Assert.Equal(0, player.DemandExpiresTick);
            Assert.Equal(Subjects.NoOverlord, player.PendingDemandFrom);
        }

        [Fact]
        public void TheDeadlineSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 125);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.PendingDemandFrom = Other(simulation, player.Id).Id;
            player.DemandExpiresTick = world.Tick + 500;

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Equal(player.DemandExpiresTick, loaded.Nation(player.Id).DemandExpiresTick);
        }
    }
}
