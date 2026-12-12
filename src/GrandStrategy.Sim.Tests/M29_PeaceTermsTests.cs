using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M29: peace is offered on terms, the other side weighs them against the war, and a machine that is
    /// losing asks the player for a white peace which the player can take or refuse.</summary>
    public class M29_PeaceTermsTests
    {
        private static NationState Other(Simulation simulation, byte skip)
        {
            for (int i = 1; i < simulation.World.Nations.Length; i++)
                if (i != skip && !simulation.World.Nations[i].IsDefeated) return simulation.World.Nations[i];
            throw new InvalidOperationException("no other nation");
        }

        private static void GainSettlementScore(Simulation simulation, NationState player, NationState enemy, PeaceTerm term, int province = -1)
        {
            var war = simulation.World.FindWar(player.Id, enemy.Id);
            Assert.NotNull(war);
            int demand = WarScore.Demand(simulation, war, term, province);
            foreach (ProvinceState ground in simulation.World.Provinces)
            {
                if (WarScore.For(simulation, war, player.Id) >= demand) break;
                if (ground.Owner == enemy.Id && ground.Controller == enemy.Id && !ground.IsCapital)
                    CombatSystem.Occupy(simulation, ground, player.Id, enemy.Id);
            }
            Assert.True(WarScore.For(simulation, war, player.Id) >= demand);
        }

        [Fact]
        public void AWinningNationRefusesAWhitePeace()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 141);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = Other(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.DeclareWar, player.Id, world.Tick, enemy.Id));
            enemy.WarExhaustion = 0;
            // the enemy is winning: it holds more ground than the player
            int give = world.CountControlledBy(player.Id) + 5;
            int moved = 0;
            for (int i = 0; i < world.Provinces.Length && moved < give; i++)
            {
                if (world.Provinces[i].Controller == enemy.Id) continue;
                world.Provinces[i].Controller = enemy.Id;
                moved++;
            }

            CommandResult refused = simulation.Apply(new SimCommand(CommandType.OfferPeace, player.Id, world.Tick, enemy.Id));
            Assert.Equal(CommandOutcome.RejectedNotAllowed, refused.Outcome);
            Assert.True(player.IsAtWarWith(enemy.Id));
        }

        [Fact]
        public void TributeTransfersMoneyOnlyWhenTheWarSupportsTheOffer()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 142);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = Other(simulation, player.Id);
            player.Treasury = 500;
            simulation.Apply(new SimCommand(CommandType.DeclareWar, player.Id, world.Tick, enemy.Id));
            enemy.WarExhaustion = 30;
            int treasuryBefore = enemy.Treasury;

            var offer = new SimCommand(CommandType.OfferPeace, player.Id, world.Tick,
                enemy.Id, -1, -1, (int)PeaceTerm.Tribute, 100);
            Assert.Equal(CommandOutcome.RejectedNotAllowed, simulation.Apply(offer).Outcome);
            Assert.Equal(500, player.Treasury);
            Assert.Equal(treasuryBefore, enemy.Treasury);
            GainSettlementScore(simulation, player, enemy, PeaceTerm.Tribute);
            CommandResult result = simulation.Apply(offer);

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(400, player.Treasury);
            Assert.Equal(treasuryBefore + 100, enemy.Treasury);
            Assert.False(player.IsAtWarWith(enemy.Id));
        }

        [Fact]
        public void AProvinceCanBeHandedOverForPeace()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 143);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = Other(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.DeclareWar, player.Id, world.Tick, enemy.Id));
            enemy.WarExhaustion = 10;
            int province = -1;
            for (int i = 0; i < world.Provinces.Length && province < 0; i++)
                if (world.Provinces[i].Owner == player.Id && world.Provinces[i].Controller == player.Id && !world.Provinces[i].IsCapital)
                    province = i;
            Assert.True(province >= 0);

            var offer = new SimCommand(CommandType.OfferPeace, player.Id, world.Tick,
                enemy.Id, province, -1, (int)PeaceTerm.CedeProvince);
            Assert.Equal(CommandOutcome.RejectedNotAllowed, simulation.Apply(offer).Outcome);
            Assert.Equal(player.Id, world.Provinces[province].Owner);
            GainSettlementScore(simulation, player, enemy, PeaceTerm.CedeProvince, province);
            CommandResult result = simulation.Apply(offer);

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(enemy.Id, world.Provinces[province].Owner);
            Assert.False(player.IsAtWarWith(enemy.Id));
        }

        [Fact]
        public void TheCapitalIsNotOnTheTable()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 144);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = Other(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.DeclareWar, player.Id, world.Tick, enemy.Id));

            CommandResult result = simulation.Apply(new SimCommand(CommandType.OfferPeace, player.Id, world.Tick,
                enemy.Id, player.CapitalProvince, -1, (int)PeaceTerm.CedeProvince));

            Assert.Equal(CommandOutcome.RejectedInvalidTarget, result.Outcome);
        }

        [Fact]
        public void ALosingMachineAsksThePlayerForPeaceAndThePlayerCanAnswer()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 145);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = Other(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.DeclareWar, enemy.Id, world.Tick, player.Id));
            enemy.WarExhaustion = 70;

            Subjugation.OfferPeaceToPlayer(simulation);

            Assert.Equal(enemy.Id, player.PendingPeaceFrom);
            Assert.True(player.PeaceExpiresTick > world.Tick);

            Assert.Equal(CommandOutcome.Accepted,
                simulation.Apply(new SimCommand(CommandType.AcceptPeace, player.Id, world.Tick)).Outcome);
            Assert.False(player.IsAtWarWith(enemy.Id));
            Assert.Equal(Subjects.NoOverlord, player.PendingPeaceFrom);
        }

        [Fact]
        public void RefusingAPeaceOfferKeepsTheWarAndIsRemembered()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 146);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = Other(simulation, player.Id);
            simulation.Apply(new SimCommand(CommandType.DeclareWar, enemy.Id, world.Tick, player.Id));
            player.PendingPeaceFrom = enemy.Id;
            player.PeaceExpiresTick = world.Tick + 100;
            byte before = enemy.Grievances[player.Id];

            Assert.Equal(CommandOutcome.Accepted,
                simulation.Apply(new SimCommand(CommandType.RefusePeace, player.Id, world.Tick)).Outcome);

            Assert.True(player.IsAtWarWith(enemy.Id));
            Assert.True(enemy.Grievances[player.Id] > before);
            bool logged = false;
            for (int i = 0; i < world.Events.Count; i++)
                if (world.Events[i].Type == EventType.PeaceRefused) logged = true;
            Assert.True(logged);
        }

        [Fact]
        public void APeaceOfferLapsesAndThePendingOfferSurvivesASave()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 147);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            NationState enemy = Other(simulation, player.Id);
            player.PendingPeaceFrom = enemy.Id;
            player.PeaceExpiresTick = world.Tick + 10;

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);
            Assert.Equal(enemy.Id, loaded.Nation(player.Id).PendingPeaceFrom);

            world.Tick += 20;
            Subjugation.ExpirePeaceOffers(simulation);
            Assert.Equal(Subjects.NoOverlord, player.PendingPeaceFrom);
        }
    }
}
