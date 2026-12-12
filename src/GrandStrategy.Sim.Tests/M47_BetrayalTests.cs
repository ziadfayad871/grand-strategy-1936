using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Politics;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M47: characters and betrayal. A man whose loyalty runs out takes an offer: a general crosses with
    /// his army, a minister sells what he knows, and a gift buys loyalty back at a real price.</summary>
    public class M47_BetrayalTests
    {
        private static General FirstGeneralOf(WorldState world, byte nation)
        {
            for (int g = 0; g < world.Generals.Count; g++)
                if (world.Generals[g].Nation == nation) return world.Generals[g];
            return null;
        }

        [Fact]
        public void AGeneralAtTheEdgeCrossesWithHisArmy()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 701);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            General general = FirstGeneralOf(world, player.Id);
            Assert.NotNull(general);
            // the general is put in command of the player's first army, so the defection has men to take with it
            Army army = null;
            for (int a = 0; a < world.Armies.Count; a++)
                if (world.Armies[a].Nation == player.Id) { army = world.Armies[a]; break; }
            Assert.NotNull(army);
            army.GeneralId = general.Id;
            // a war and a man with nothing left to lose
            player.AtWarWith.Add(2);
            general.Loyalty = 0;
            byte before = army.Nation;

            for (int month = 0; month < 60 && army.Nation == before; month++) Betrayal.Monthly(simulation);

            Assert.NotEqual(before, army.Nation);
            Assert.Equal(army.Nation, general.Nation);
        }

        [Fact]
        public void AGeneralWithNoWarToGoToStays()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 702);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            General general = FirstGeneralOf(world, player.Id);
            player.AtWarWith.Clear();
            general.Loyalty = 0;
            byte before = general.Nation;

            for (int month = 0; month < 60; month++) Betrayal.Monthly(simulation);

            Assert.Equal(before, general.Nation);
        }

        [Fact]
        public void AMinisterWhoSellsOutCostsTheTreasuryAndStability()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 703);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 1000;
            player.Stability = 80;
            player.Ministers[0].Loyalty = 0;
            int treasury = player.Treasury;
            byte stability = player.Stability;

            for (int month = 0; month < 60 && player.Treasury == treasury; month++) Betrayal.Monthly(simulation);

            Assert.True(player.Treasury < treasury);
            Assert.True(player.Stability < stability);
            Assert.True(player.Ministers[0].Loyalty > 0);
        }

        [Fact]
        public void AGiftBuysLoyaltyAndCostsMoney()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 704);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            General general = FirstGeneralOf(world, player.Id);
            general.Loyalty = 10;
            player.Treasury = 500;

            CommandResult result = Betrayal.Gift(simulation,
                new SimCommand(CommandType.GiftCharacter, player.Id, 0, 0, -1, -1, 2, general.Id), player);

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(10 + Betrayal.GiftLoyalty, general.Loyalty);
            Assert.Equal(500 - Betrayal.GiftCost, player.Treasury);
        }

        [Fact]
        public void AGiftWithNoMoneyIsRefused()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 705);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            player.Treasury = 0;
            player.Ministers[0].Loyalty = 5;

            CommandResult result = Betrayal.Gift(simulation,
                new SimCommand(CommandType.GiftCharacter, player.Id, 0, 0, -1, -1, 1, 0), player);

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Equal(5, player.Ministers[0].Loyalty);
        }

        [Fact]
        public void TheRiskCountFollowsTheLoyalty()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 706);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            for (int m = 0; m < player.Ministers.Length; m++) player.Ministers[m].Loyalty = 90;
            for (int g = 0; g < world.Generals.Count; g++) if (world.Generals[g].Nation == player.Id) world.Generals[g].Loyalty = 90;
            Assert.Equal(0, Betrayal.AtRisk(world, player.Id));

            player.Ministers[0].Loyalty = 5;
            Assert.Equal(1, Betrayal.AtRisk(world, player.Id));
        }
    }
}
