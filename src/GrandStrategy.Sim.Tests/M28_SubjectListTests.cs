using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M28: a nation can name its own subjects, whether or not they share a border with it, and the list
    /// is derived from the world rather than stored anywhere.</summary>
    public class M28_SubjectListTests
    {
        private static NationState Other(Simulation simulation, byte skip)
        {
            for (int i = 1; i < simulation.World.Nations.Length; i++)
                if (i != skip && !simulation.World.Nations[i].IsDefeated) return simulation.World.Nations[i];
            throw new InvalidOperationException("no other nation");
        }

        [Fact]
        public void ANationWithNoSubjectsListsNone()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 131);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            Assert.Empty(simulation.World.SubjectsOf(player.Id));
        }

        [Fact]
        public void ASubjectAppearsInItsOverlordsList()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 132);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState subject = Other(simulation, player.Id);
            subject.Subject = SubjectKind.Vassal;
            subject.Overlord = player.Id;

            var subjects = world.SubjectsOf(player.Id);

            Assert.Single(subjects);
            Assert.Equal(subject.Id, subjects[0]);
            Assert.Empty(world.SubjectsOf(subject.Id));
        }

        [Fact]
        public void AProtectorateCountsAsASubjectToo()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 133);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState protectorate = Other(simulation, player.Id);
            protectorate.Subject = SubjectKind.Protectorate;
            protectorate.Overlord = player.Id;

            Assert.Contains(protectorate.Id, world.SubjectsOf(player.Id));
        }

        [Fact]
        public void ADefeatedSubjectDropsOffTheList()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 134);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState subject = Other(simulation, player.Id);
            subject.Subject = SubjectKind.Vassal;
            subject.Overlord = player.Id;
            subject.IsDefeated = true;

            Assert.Empty(world.SubjectsOf(player.Id));
        }

        [Fact]
        public void TheListFollowsTheWorldThroughASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 135);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState subject = Other(simulation, player.Id);
            subject.Subject = SubjectKind.Vassal;
            subject.Overlord = player.Id;

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);

            Assert.Contains(subject.Id, loaded.SubjectsOf(player.Id));
        }
    }
}
