using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M44: ports and customs. The tariff is the player's lever, the money is real, a high tariff feeds
    /// the smugglers, and the setting survives a save.</summary>
    public class M44_CustomsTests
    {
        /// <summary>Puts a port on a coastal province the player holds, which is what a customs house needs.</summary>
        private static int GiveThePlayerAPort(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Controller != world.PlayerNation) continue;
                if (!simulation.Map.Provinces[p].IsCoastal) continue;
                world.Provinces[p].Building = (byte)BuildingKind.Port;
                world.Provinces[p].BuildProgress = 100;
                return p;
            }
            return -1;
        }

        [Fact]
        public void APortCollectsMoreWhenTheTariffIsHigher()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 401);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int port = GiveThePlayerAPort(simulation);
            Assert.True(port >= 0);
            world.Provinces[port].Wealth = 80;

            player.TariffRate = 10;
            double low = Customs.Revenue(world, player, simulation.Map);
            player.TariffRate = 30;
            double high = Customs.Revenue(world, player, simulation.Map);

            Assert.True(low > 0);
            Assert.True(high > low);
            Assert.Equal(low * 3, high, 4);
        }

        [Fact]
        public void AHighTariffCostsOrderInThePortProvinces()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 402);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);
            int port = GiveThePlayerAPort(simulation);
            world.Provinces[port].Unrest = 10;

            player.TariffRate = Customs.SmugglingThreshold;
            Customs.Monthly(world, simulation.Map);
            Assert.Equal(10, world.Provinces[port].Unrest);

            player.TariffRate = Customs.SmugglingThreshold + 15;
            Customs.Monthly(world, simulation.Map);
            Assert.True(world.Provinces[port].Unrest > 10);
        }

        [Fact]
        public void TheTariffSurvivesASaveAndLoad()
        {
            Simulation original = SimFixture.NewSimulation(seed: 403);
            NationState player = original.World.Nation(original.World.PlayerNation);
            player.TariffRate = 33;

            byte[] save = original.Save();
            Simulation restored = Simulation.Load(save, SimFixture.Map, new SimulationConfig());

            Assert.Equal(33, restored.World.Nation(restored.World.PlayerNation).TariffRate);
            Assert.Equal(original.Save(), restored.Save());
        }

        [Fact]
        public void TheCommandOnlyAcceptsARealTariff()
        {
            Simulation simulation = SimFixture.NewSimulation(seed: 404);
            WorldState world = simulation.World;
            NationState player = world.Nation(world.PlayerNation);

            var rejected = Customs.SetTariff(simulation, new GrandStrategy.Sim.Commands.SimCommand(GrandStrategy.Sim.Commands.CommandType.SetTariff, player.Id, 0, 0, -1, -1, Customs.MaxTariff + 1), player);
            Assert.NotEqual(GrandStrategy.Sim.Commands.CommandOutcome.Accepted, rejected.Outcome);
            Assert.Equal(Customs.DefaultTariff, player.TariffRate);

            var accepted = Customs.SetTariff(simulation, new GrandStrategy.Sim.Commands.SimCommand(GrandStrategy.Sim.Commands.CommandType.SetTariff, player.Id, 0, 0, -1, -1, 20), player);
            Assert.Equal(GrandStrategy.Sim.Commands.CommandOutcome.Accepted, accepted.Outcome);
            Assert.Equal(20, player.TariffRate);
        }
    }
}
