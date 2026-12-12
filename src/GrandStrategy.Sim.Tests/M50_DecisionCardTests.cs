using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M50: events and decision cards. A card lands, every answer moves real state, and an unanswered card
    /// is dropped after its months are up.</summary>
    public class M50_DecisionCardTests
    {
        private static void DealACard(Simulation simulation, int cardId)
        {
            simulation.World.PendingCard = cardId;
            simulation.World.PendingCardSince = simulation.World.Tick;
        }

        [Fact]
        public void ACardLandsAfterTheQuietMonths()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 1001);
            WorldState world = simulation.World;
            world.LastCardTick = 0;
            world.PendingCard = 0;

            for (int month = 0; month < 6 && world.PendingCard == 0; month++)
            {
                world.Tick += simulation.Config.EconomyTicks;   // a month has to pass for the card to be due
                DecisionCards.Monthly(simulation);
            }

            Assert.NotEqual(0, world.PendingCard);
            Assert.NotNull(DecisionCards.ById(world.PendingCard));
        }

        [Fact]
        public void AnsweringMovesTheStateAndClearsTheDesk()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 1002);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 1000;
            player.Stability = 60;
            int province = -1;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == player.Id) { province = p; break; }
            world.Provinces[province].Literacy = 20;
            DealACard(simulation, 3);   // village schools: fund them costs 70 and raises literacy by 3

            CommandResult result = DecisionCards.Answer(simulation,
                new SimCommand(CommandType.AnswerCard, player.Id, 0, 0, -1, -1, 0), player);

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(930, player.Treasury);
            Assert.Equal(23, world.Provinces[province].Literacy);
            Assert.Equal(0, world.PendingCard);
        }

        [Fact]
        public void AnAnswerThatCannotBePaidIsRefusedAndTheCardStays()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 1003);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 10;
            DealACard(simulation, 3);

            CommandResult result = DecisionCards.Answer(simulation,
                new SimCommand(CommandType.AnswerCard, player.Id, 0, 0, -1, -1, 0), player);

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Equal(3, world.PendingCard);
            Assert.Equal(10, player.Treasury);
        }

        [Fact]
        public void AnAnswerThatDoesNotExistIsRefused()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 1004);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            DealACard(simulation, 1);

            CommandResult result = DecisionCards.Answer(simulation,
                new SimCommand(CommandType.AnswerCard, player.Id, 0, 0, -1, -1, 9), player);

            Assert.NotEqual(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(1, world.PendingCard);
        }

        [Fact]
        public void AnUnansweredCardIsDropped()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 1005);
            WorldState world = simulation.World;
            DealACard(simulation, 2);
            world.PendingCardSince = world.Tick - (DecisionCards.ExpiryMonths + 1) * simulation.Config.EconomyTicks;

            DecisionCards.Monthly(simulation);

            Assert.Equal(0, world.PendingCard);
        }
    }
}
