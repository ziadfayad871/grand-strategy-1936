using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M20: a beaten nation can be made a vassal, it pays tribute out of its own income, it fights its
    /// overlord's war and cannot start its own, and the whole thing survives a save.</summary>
    public class M20_SubjectTests
    {
        private static NationState Other(Simulation simulation)
        {
            WorldState world = simulation.World;
            NationState biggest = null;
            int best = -1;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                if (i == world.PlayerNation || world.Nations[i].IsDefeated) continue;
                int size = world.CountControlledBy((byte)i);
                if (size > best) { best = size; biggest = world.Nations[i]; }
            }
            if (biggest == null) throw new InvalidOperationException("no other nation");
            return biggest;
        }

        private static void DeclareWarOn(Simulation simulation, NationState actor, NationState target)
        {
            simulation.Apply(new SimCommand(CommandType.DeclareWar, actor.Id, simulation.World.Tick, target.Id));
        }

        [Fact]
        public void AWonWarCanBeEndedByMakingTheEnemyAVassal()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 51);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            NationState enemy = Other(simulation);
            player.Treasury = 500;
            DeclareWarOn(simulation, player, enemy);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.DemandSubmission,
                player.Id, simulation.World.Tick, (byte)enemy.Id, -1, -1, (int)SubjectKind.Vassal));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(SubjectKind.Vassal, enemy.Subject);
            Assert.Equal(player.Id, enemy.Overlord);
            Assert.False(player.IsAtWarWith(enemy.Id));
            Assert.Equal(500 - Subjects.DemandCost, player.Treasury);
        }

        [Fact]
        public void ANationTwiceYourSizeIsNotMadeToSubmitInPeace()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 52);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            NationState enemy = Other(simulation);
            player.Treasury = 500;
            int mine = simulation.World.CountControlledBy(player.Id);
            int theirs = simulation.World.CountControlledBy(enemy.Id);
            Assert.True(mine < theirs * 2, "the fixture expects the other nation to be big enough to refuse");

            CommandResult result = simulation.Apply(new SimCommand(CommandType.DemandSubmission,
                player.Id, simulation.World.Tick, (byte)enemy.Id, -1, -1, (int)SubjectKind.Vassal));

            Assert.Equal(CommandOutcome.RejectedNotAllowed, result.Outcome);
            Assert.Equal(SubjectKind.Independent, enemy.Subject);
        }

        [Fact]
        public void WithoutTheEnvoysMoneyNothingIsDemanded()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 53);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            NationState enemy = Other(simulation);
            player.Treasury = 0;
            DeclareWarOn(simulation, player, enemy);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.DemandSubmission,
                player.Id, simulation.World.Tick, (byte)enemy.Id, -1, -1, (int)SubjectKind.Protectorate));

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Equal(SubjectKind.Independent, enemy.Subject);
        }

        [Fact]
        public void AVassalPaysPartOfItsIncomeToTheOverlord()
        {
            Simulation plain = SimFixture.NewSimulation(seed: 54);
            Simulation taxed = SimFixture.NewSimulation(seed: 54);
            NationState subjectPlain = Other(plain);
            NationState subjectTaxed = taxed.World.Nation(subjectPlain.Id);
            NationState overlordPlain = plain.World.Nation(plain.World.PlayerNation);
            NationState overlordTaxed = taxed.World.Nation(taxed.World.PlayerNation);
            subjectTaxed.Subject = SubjectKind.Vassal;
            subjectTaxed.Overlord = overlordTaxed.Id;

            int subjectBefore = subjectPlain.Treasury;
            int overlordBefore = overlordPlain.Treasury;
            GrandStrategy.Sim.Engine.EconomySystem.Monthly(plain);
            GrandStrategy.Sim.Engine.EconomySystem.Monthly(taxed);

            int plainSubjectDelta = subjectPlain.Treasury - subjectBefore;
            int taxedSubjectDelta = subjectTaxed.Treasury - subjectBefore;
            int paid = plainSubjectDelta - taxedSubjectDelta;
            int plainOverlordDelta = overlordPlain.Treasury - overlordBefore;
            int taxedOverlordDelta = overlordTaxed.Treasury - overlordBefore;
            Assert.True(paid > 0, "the vassal hands over a share of what it collects");
            Assert.True(subjectTaxed.Treasury >= 0);
            Assert.True(taxedOverlordDelta >= plainOverlordDelta,
                "the overlord collects at least what it would have without the tribute");
        }

        [Fact]
        public void AVassalFightsItsOverlordsWarAndCannotStartItsOwn()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 55);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState vassal = Other(simulation);
            NationState third = null;
            for (int i = 1; i < world.Nations.Length; i++)
                if (i != player.Id && i != vassal.Id && !world.Nations[i].IsDefeated) { third = world.Nations[i]; break; }
            player.Treasury = 1000;
            DeclareWarOn(simulation, player, vassal);
            simulation.Apply(new SimCommand(CommandType.DemandSubmission,
                player.Id, world.Tick, (byte)vassal.Id, -1, -1, (int)SubjectKind.Vassal));

            CommandResult ownWar = simulation.Apply(new SimCommand(CommandType.DeclareWar,
                vassal.Id, world.Tick, third.Id));
            Assert.Equal(CommandOutcome.RejectedNotAllowed, ownWar.Outcome);

            DeclareWarOn(simulation, player, third);
            Assert.True(vassal.IsAtWarWith(third.Id), "the vassal is dragged into its overlord's war");
        }

        [Fact]
        public void TheSubjectRelationSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 56);
            NationState player = simulation.World.Nation(simulation.World.PlayerNation);
            NationState enemy = Other(simulation);
            player.Treasury = 500;
            DeclareWarOn(simulation, player, enemy);
            simulation.Apply(new SimCommand(CommandType.DemandSubmission,
                player.Id, simulation.World.Tick, (byte)enemy.Id, -1, -1, (int)SubjectKind.Protectorate));

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);
            NationState restored = loaded.Nation(enemy.Id);
            Assert.Equal(SubjectKind.Protectorate, restored.Subject);
            Assert.Equal(player.Id, restored.Overlord);
        }
    }
}
