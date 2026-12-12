using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>
    /// M39: the province card may only print what the supply system actually does. The level a province carries,
    /// the distance it came from, and the share of strength that level is worth in a fight all come from here.
    /// </summary>
    public class M39_SupplyEffectTests
    {
        [Fact]
        public void AFullySuppliedArmyBringsAllItsStrengthAndADryOneBringsFortyFivePercent()
        {
            Assert.Equal(1.0, CombatSystem.SupplyFactor(100), 3);
            Assert.Equal(0.45, CombatSystem.SupplyFactor(0), 3);
            Assert.Equal(0.725, CombatSystem.SupplyFactor(50), 3);
            // a value outside the byte range cannot inflate the number the card prints
            Assert.Equal(1.0, CombatSystem.SupplyFactor(180), 3);
            Assert.Equal(0.45, CombatSystem.SupplyFactor(-40), 3);
        }

        [Fact]
        public void SupplyGetsWeakerTheFurtherItRunsAndTheCapitalIsTheSource()
        {
            Simulation simulation = SimFixture.NewSimulation();
            WorldState world = simulation.World;
            int capital = world.Nation(world.PlayerNation).CapitalProvince;

            Assert.Equal(0, world.SupplyDistance[capital]);
            Assert.True(world.Provinces[capital].SupplyLevel >= 90);

            // every province the engine reached has a level consistent with the distance it recorded, so the card
            // never shows a level the network did not produce
            int config = simulation.Config.SupplyLossPerHop;
            int checkedProvinces = 0;
            for (int i = 0; i < world.SupplyDistance.Length; i++)
            {
                int distance = world.SupplyDistance[i];
                if (distance <= 0) continue;
                int expected = 100 - distance * config;
                if (expected < 10) expected = 10;
                if (expected > 100) expected = 100;
                if (world.Provinces[i].Controller == 0) continue;
                Assert.True(world.Provinces[i].SupplyLevel <= expected);
                checkedProvinces++;
            }
            Assert.True(checkedProvinces > 10);
        }
    }
}
