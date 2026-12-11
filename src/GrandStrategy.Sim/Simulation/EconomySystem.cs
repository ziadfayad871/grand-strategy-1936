using System;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Engine
{
    /// <summary>Monthly money and manpower. Income comes from the provinces a nation actually holds, not from what it claims.</summary>
    public static class EconomySystem
    {
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            SimulationConfig config = simulation.Config;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated) continue;
                nation.TradeIncome = 0;

                double income = 0;
                long population = 0;
                for (int p = 0; p < world.Provinces.Length; p++)
                {
                    ProvinceState province = world.Provinces[p];
                    if (province.Controller != nation.Id) continue;
                    income += province.Wealth * (nation.TaxRate / 100.0) * config.TaxIncomePerWealth;
                    population += province.Population;
                }

                double upkeep = 0;
                for (int a = 0; a < world.Armies.Count; a++)
                    if (world.Armies[a].Nation == nation.Id) upkeep += world.Armies[a].Strength * config.ArmyUpkeepPerThousand;

                nation.Treasury += (int)Math.Round(income - upkeep);
                if (nation.Treasury < 0)
                {
                    nation.Treasury = 0;
                    nation.Stability = (byte)Math.Max(0, nation.Stability - 2);
                }
                if (nation.Treasury > config.MaxTreasury) nation.Treasury = config.MaxTreasury;

                nation.Manpower += (int)Math.Max(1, population / 4000);
                if (nation.WarExhaustion > 0 && nation.AtWarWith.Count == 0) nation.WarExhaustion--;
            }

            GrandStrategy.Sim.Economy.ProductionSystem.Monthly(simulation);
            GrandStrategy.Sim.Economy.Chokepoints.Monthly(simulation);
            GrandStrategy.Sim.Economy.AutoBuilder.Monthly(simulation);
            GrandStrategy.Sim.Diplomacy.Coalitions.Monthly(simulation);
            GoalSystem.Monthly(simulation);
        }
    }
}
