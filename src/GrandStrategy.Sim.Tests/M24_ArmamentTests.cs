using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.World;
using Xunit;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>M24: armour and aircraft are bought for one army, need military industry behind them, multiply
    /// what the men can do, and survive a save.</summary>
    public class M24_ArmamentTests
    {
        private static Simulation Setup(ulong seed, out NationState player, out Army army, out int provinceId)
        {
            Simulation simulation = SimFixture.NewSimulation(seed: seed);
            player = simulation.World.Nation(simulation.World.PlayerNation);
            player.Treasury = 1000;
            army = null;
            provinceId = -1;
            for (int i = 0; i < simulation.World.Armies.Count && army == null; i++)
                if (simulation.World.Armies[i].Nation == player.Id)
                {
                    army = simulation.World.Armies[i];
                    provinceId = army.ProvinceId;
                }
            Assert.NotNull(army);
            return simulation;
        }

        private static void GiveIndustry(Simulation simulation, NationState player)
        {
            for (int i = 0; i < simulation.World.Provinces.Length; i++)
            {
                ProvinceState province = simulation.World.Provinces[i];
                if (province.Controller != player.Id) continue;
                province.Building = (byte)BuildingKind.MilitaryIndustry;
                province.BuildProgress = 100;
                return;
            }
            Assert.Fail("the player holds no province to put a factory in");
        }

        [Fact]
        public void WithoutMilitaryIndustryNothingIsBought()
        {
            NationState player; Army army; int province;
            Simulation simulation = Setup(91, out player, out army, out province);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.BuyTanks, player.Id,
                simulation.World.Tick, 0, -1, army.Id));

            Assert.Equal(CommandOutcome.RejectedNotAllowed, result.Outcome);
            Assert.Equal(0, army.Tanks);
            Assert.Equal(1000, player.Treasury);
        }

        [Fact]
        public void ATankCostsItsPriceAndRaisesTheArmysPower()
        {
            NationState player; Army army; int province;
            Simulation simulation = Setup(92, out player, out army, out province);
            GiveIndustry(simulation, player);
            ProvinceState provinceState = simulation.World.Provinces[province];
            double before = CombatSystem.EstimatePower(simulation, army, provinceState, false);

            CommandResult result = simulation.Apply(new SimCommand(CommandType.BuyTanks, player.Id,
                simulation.World.Tick, 0, -1, army.Id));

            Assert.Equal(CommandOutcome.Accepted, result.Outcome);
            Assert.Equal(1, army.Tanks);
            Assert.Equal(1000 - Armament.TankCost, player.Treasury);
            double after = CombatSystem.EstimatePower(simulation, army, provinceState, false);
            Assert.True(after > before, "a tank makes the same men hit harder");
            Assert.Equal(1.02, army.EquipmentMultiplier, 3);
        }

        [Fact]
        public void APlaneIsWorthMoreThanATank()
        {
            NationState player; Army army; int province;
            Simulation simulation = Setup(93, out player, out army, out province);
            GiveIndustry(simulation, player);

            Assert.Equal(CommandOutcome.Accepted, simulation.Apply(new SimCommand(CommandType.BuyPlanes, player.Id,
                simulation.World.Tick, 0, -1, army.Id)).Outcome);

            Assert.Equal(1, army.Planes);
            Assert.Equal(1000 - Armament.PlaneCost, player.Treasury);
            Assert.Equal(1.05, army.EquipmentMultiplier, 3);
        }

        [Fact]
        public void WithoutMoneyNothingIsBought()
        {
            NationState player; Army army; int province;
            Simulation simulation = Setup(94, out player, out army, out province);
            GiveIndustry(simulation, player);
            player.Treasury = Armament.PlaneCost - 1;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.BuyPlanes, player.Id,
                simulation.World.Tick, 0, -1, army.Id));

            Assert.Equal(CommandOutcome.RejectedInsufficientFunds, result.Outcome);
            Assert.Equal(0, army.Planes);
        }

        [Fact]
        public void AnArmyCannotBeArmedPastItsCeiling()
        {
            NationState player; Army army; int province;
            Simulation simulation = Setup(95, out player, out army, out province);
            GiveIndustry(simulation, player);
            army.Tanks = Armament.MaxTanks;

            CommandResult result = simulation.Apply(new SimCommand(CommandType.BuyTanks, player.Id,
                simulation.World.Tick, 0, -1, army.Id));

            Assert.Equal(CommandOutcome.RejectedNotAllowed, result.Outcome);
            Assert.Equal(Armament.MaxTanks, army.Tanks);
        }

        [Fact]
        public void EquipmentSurvivesASave()
        {
            NationState player; Army army; int province;
            Simulation simulation = Setup(96, out player, out army, out province);
            army.Tanks = 7;
            army.Planes = 3;

            byte[] bytes = GrandStrategy.Sim.Persistence.SaveCodec.Write(simulation);
            WorldState loaded = GrandStrategy.Sim.Persistence.SaveCodec.ReadWorld(bytes, simulation.Map);
            Army restored = loaded.ArmyById(army.Id);

            Assert.NotNull(restored);
            Assert.Equal(7, restored.Tanks);
            Assert.Equal(3, restored.Planes);
        }
    }
}
