using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M25: a machine nation asks a beaten enemy to submit, a person gets asked rather than told, and a
    /// competent foreign minister cools the grudges its country carries.</summary>
    public class M25_SubjugationTests
    {
        private static NationState Other(Simulation simulation, byte skip)
        {
            for (int i = 1; i < simulation.World.Nations.Length; i++)
                if (i != skip && !simulation.World.Nations[i].IsDefeated) return simulation.World.Nations[i];
            throw new InvalidOperationException("no other nation");
        }

        [Fact]
        public void ADemandNeedsAWarAndABeatEnemy()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 101);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState other = Other(simulation, player.Id);
            player.Treasury = 500;
            other.Treasury = 500;

            Assert.False(Subjugation.WouldDemand(world, other, player), "no war, no demand");

            simulation.Apply(new SimCommand(CommandType.DeclareWar, player.Id, world.Tick, other.Id));
            player.WarExhaustion = 90;   // the one being asked must be worn down
            // the player is not beaten yet: it must be much smaller than the demander for the ratio to pass
            int mine = world.CountControlledBy(player.Id);
            int theirs = world.CountControlledBy(other.Id);
            // the demander (other) must be the larger side
            bool ratio = theirs * 100 >= mine * Subjugation.ProvinceRatioPercent;
            Assert.Equal(ratio, Subjugation.WouldDemand(world, other, player));
        }

        [Fact]
        public void AMachineNationDemandsAndTheOtherMachineSubmits()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 102);
            WorldState world = simulation.World;
            NationState a = Other(simulation, world.PlayerNation);
            NationState b = Other(simulation, a.Id);
            Assert.NotEqual(a.Id, b.Id);
            a.Treasury = 500;
            b.WarExhaustion = 90;
            simulation.Apply(new SimCommand(CommandType.DeclareWar, a.Id, world.Tick, b.Id));
            // make a much the larger of the two, the way a won war leaves it
            int needed = world.CountControlledBy(b.Id) * Subjugation.ProvinceRatioPercent / 100;
            int give = 0;
            for (int i = 0; i < world.Provinces.Length && give < needed; i++)
            {
                if (world.Provinces[i].Controller == b.Id) continue;
                world.Provinces[i].Controller = a.Id;
                give++;
            }
            Assert.True(Subjugation.WouldDemand(world, a, b));

            simulation.Apply(new SimCommand(CommandType.DemandSubmission, a.Id, world.Tick, b.Id, -1, -1, (int)SubjectKind.Vassal));

            Assert.Equal(SubjectKind.Vassal, b.Subject);
            Assert.Equal(a.Id, b.Overlord);
        }

        [Fact]
        public void APersonIsAskedRatherThanTold()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 103);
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
            Assert.Equal(SubjectKind.Independent, player.Subject);
            bool logged = false;
            for (int i = 0; i < world.Events.Count; i++)
                if (world.Events[i].Type == EventType.SubmissionDemanded) logged = true;
            Assert.True(logged);
        }

        [Fact]
        public void SubmittingKeepsTheCountryAndRefusingKeepsTheWar()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 104);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState ai = Other(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.DeclareWar, ai.Id, world.Tick, player.Id));

            player.PendingDemandFrom = ai.Id;
            CommandResult accepted = simulation.Apply(new SimCommand(CommandType.AcceptSubmission, player.Id, world.Tick));
            Assert.Equal(CommandOutcome.Accepted, accepted.Outcome);
            Assert.Equal(SubjectKind.Vassal, player.Subject);
            Assert.Equal(ai.Id, player.Overlord);
            Assert.False(player.IsAtWarWith(ai.Id));
            Assert.Equal(Subjects.NoOverlord, player.PendingDemandFrom);

            // a second demand, refused this time
            player.Subject = SubjectKind.Independent;
            player.Overlord = Subjects.NoOverlord;
            player.PendingDemandFrom = ai.Id;
            byte before = ai.Grievances[player.Id];
            CommandResult refused = simulation.Apply(new SimCommand(CommandType.RefuseSubmission, player.Id, world.Tick));
            Assert.Equal(CommandOutcome.Accepted, refused.Outcome);
            Assert.Equal(SubjectKind.Independent, player.Subject);
            Assert.True(ai.Grievances[player.Id] > before);
        }

        [Fact]
        public void WithNoDemandWaitingThereIsNothingToAnswer()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 105);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            Assert.Equal(CommandOutcome.RejectedInvalidTarget,
                simulation.Apply(new SimCommand(CommandType.AcceptSubmission, player.Id, simulation.World.Tick)).Outcome);
            Assert.Equal(SubjectKind.Independent, player.Subject);
        }

        [Fact]
        public void ACompetentForeignMinisterCoolsGrudges()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 106);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Ministers[3] = new Minister(90, 50);
            for (int g = 0; g < player.Grievances.Length; g++) player.Grievances[g] = 40;

            Subjugation.DecayGrievances(world);

            Assert.Equal(38, player.Grievances[1]);

            NationState weak = Other(simulation, player.Id);
            weak.Ministers[3] = new Minister(20, 50);
            for (int g = 0; g < weak.Grievances.Length; g++) weak.Grievances[g] = 40;
            Subjugation.DecayGrievances(world);
            Assert.Equal(40, weak.Grievances[player.Id]);
        }

        [Fact]
        public void APendingDemandSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 107);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.PendingDemandFrom = Other(simulation, player.Id).Id;

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Equal(player.PendingDemandFrom, loaded.Nation(player.Id).PendingDemandFrom);
        }
    }
}
