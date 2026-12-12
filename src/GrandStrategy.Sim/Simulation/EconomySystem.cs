using System;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Engine
{
    /// <summary>Monthly money and manpower. Income comes from the provinces a nation actually holds, not from what it claims.</summary>
    public static class EconomySystem
    {
        /// <summary>The monthly change a nation is on course for, using the same arithmetic <see cref="Monthly"/>
        /// applies. The bar shows these numbers, so a rate and the money it produces can never disagree.</summary>
        public static void Projected(Simulation simulation, int nationId, out double income, out double upkeep, out int manpower)
        {
            WorldState world = simulation.World;
            SimulationConfig config = simulation.Config;
            income = 0;
            upkeep = 0;
            manpower = 0;
            if (nationId <= 0 || nationId >= world.Nations.Length) return;
            NationState nation = world.Nations[nationId];
            long population = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation.Id) continue;
                income += province.Wealth * (nation.TaxRate / 100.0) * config.TaxIncomePerWealth *
                          GrandStrategy.Sim.World.Governments.TaxMultiplier(nation.Government) *
                          GrandStrategy.Sim.World.Ministries.CompetenceMultiplier(nation.Ministers[0].Competence);
                population += province.Population;
            }
            // the difficulty level is money the player actually sees, so the projection has to include it
            income *= Difficulty.IncomeMultiplier(world, nationId);
            for (int a = 0; a < world.Armies.Count; a++)
                if (world.Armies[a].Nation == nation.Id) upkeep += world.Armies[a].Strength * config.ArmyUpkeepPerThousand;
            manpower = (int)Math.Max(1, population / 4000 * Difficulty.ManpowerMultiplier(world, nationId));
        }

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
                    // unrest costs money: a province at 100 unrest collects half of what a quiet one would
                    income += province.Wealth * (nation.TaxRate / 100.0) * config.TaxIncomePerWealth *
                              GrandStrategy.Sim.World.Governments.TaxMultiplier(nation.Government) *
                              GrandStrategy.Sim.World.Ministries.CompetenceMultiplier(nation.Ministers[0].Competence) *
                              (1.0 - province.Unrest / 200.0);
                    population += province.Population;
                }

                // membership pays or costs before anything else touches the ledger
                income *= OrganizationSystem.IncomeMultiplier(world, nation.Id);
                // a blockade is a cut to the money, not a message on a screen
                income *= GrandStrategy.Sim.Military.NavySystem.BlockadeMultiplier(world, nation.Id);
                income *= GrandStrategy.Sim.Science.ResearchSystem.IncomeMultiplier(world, nation.Id);
                // a sanction is a hole in the income, and a trade pact is a lift on it
                income *= GrandStrategy.Sim.Economy.TradeSystem.IncomeMultiplier(world, nation.Id);
                // and prices take their cut of everything the treasury collects
                income *= GrandStrategy.Sim.Economy.CentralBank.IncomeMultiplier(world, nation.Id);
                // and the level the campaign was started at
                income *= Difficulty.IncomeMultiplier(world, nation.Id);

                double upkeep = 0;
                for (int a = 0; a < world.Armies.Count; a++)
                    if (world.Armies[a].Nation == nation.Id) upkeep += world.Armies[a].Strength * config.ArmyUpkeepPerThousand;

                // a subject sends a share of what it collects to its overlord
                double tribute = 0;
                if (nation.Overlord != GrandStrategy.Sim.World.Subjects.NoOverlord)
                {
                    NationState overlord = world.Nation(nation.Overlord);
                    if (overlord != null && !overlord.IsDefeated && income > 0)
                    {
                        tribute = income * GrandStrategy.Sim.World.Subjects.TributeShare(nation.Subject);
                        overlord.Treasury += (int)Math.Round(tribute);
                        if (overlord.Treasury > config.MaxTreasury) overlord.Treasury = config.MaxTreasury;
                    }
                }
                nation.Treasury += (int)Math.Round(income - upkeep - tribute);
                if (nation.Treasury < 0)
                {
                    nation.Treasury = 0;
                    nation.Stability = (byte)Math.Max(0, nation.Stability - 2);
                }
                if (nation.Treasury > config.MaxTreasury) nation.Treasury = config.MaxTreasury;

                nation.Manpower += (int)Math.Max(1, population / 4000 *
                    GrandStrategy.Sim.World.Ministries.CompetenceMultiplier(nation.Ministers[1].Competence) *
                    Difficulty.ManpowerMultiplier(world, nation.Id));
                if (nation.WarExhaustion > 0 && nation.AtWarWith.Count == 0) nation.WarExhaustion--;
            }

            OrganizationSystem.Monthly(simulation);
            GrandStrategy.Sim.Economy.DebtSystem.Monthly(simulation);
            GrandStrategy.Sim.Economy.Demography.Monthly(simulation);
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation == null || nation.IsDefeated) continue;
                int drift = OrganizationSystem.StabilityDrift(world, nation.Id);
                if (drift != 0) nation.Stability = (byte)Math.Max(0, Math.Min(100, nation.Stability + drift));
            }
            ReligionSystem.Monthly(simulation);
            GrandStrategy.Sim.Economy.ProductionSystem.Monthly(simulation);
            GrandStrategy.Sim.Economy.Chokepoints.Monthly(simulation);
            GrandStrategy.Sim.Economy.AutoBuilder.Monthly(simulation);
            GrandStrategy.Sim.Diplomacy.Coalitions.Monthly(simulation);
            GoalSystem.Monthly(simulation);
        }
    }
}
