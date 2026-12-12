using System;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>
    /// What a province makes and what it eats. Food and water keep the population alive and calm, goods can be sold,
    /// weapons feed the army. A shortage is not a footnote: it costs population, raises unrest and bleeds strength
    /// from the armies, so the player feels it in the first few turns rather than at turn forty.
    /// </summary>
    public static class ProductionSystem
    {
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            SimulationConfig config = simulation.Config;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated) continue;
                nation.Food = 0; nation.Water = 0; nation.Goods = 0; nation.Weapons = 0;
            }

            int armyWeaponsNeeded = 0;
            for (int a = 0; a < world.Armies.Count; a++)
            {
                Army army = world.Armies[a];
                if (army.Nation == 0) continue;
                armyWeaponsNeeded += Math.Max(1, army.Strength / 40);
            }

            // one resource reading per nation for the whole month, not one per province
            ResourceLine[][] resourceLines = new ResourceLine[world.Nations.Length][];
            for (int i = 1; i < world.Nations.Length; i++)
                if (world.Nations[i] != null) resourceLines[i] = Resources.Compute(world, world.Nations[i]);

            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller == 0) continue;
                NationState nation = world.Nation(province.Controller);
                if (nation == null || nation.IsDefeated) continue;

                AdvanceConstruction(simulation, province);

                BuildingSpec spec = Buildings.Of((BuildingKind)province.Building);
                // production is measured in rations: what the province's own people eat and drink is the yardstick,
                // so the numbers mean the same thing whatever the population scale of the province
                double eatsRations = Math.Max(1.0, province.Population / (double)config.PeoplePerFoodUnit);
                double drinksRations = Math.Max(1.0, province.Population / (double)config.PeoplePerWaterUnit);
                double food = eatsRations * config.FoodSelfSufficiency;
                double water = WaterOutput(simulation, province);
                double goods = Math.Max(1.0, province.Wealth * config.GoodsPerWealth);
                double weapons = Math.Max(1.0, province.Population / (double)config.PeoplePerWeaponsUnit);
                double trade = 0, tax = 0;
                if (spec != null)
                {
                    food *= 1.0 + spec.Food;
                    water *= 1.0 + spec.Water;
                    goods *= 1.0 + spec.Goods;
                    weapons *= 1.0 + spec.Weapons;
                    trade += spec.Trade;
                    tax += spec.Tax;
                }

                // what the country digs up caps what its factories can make: coal and iron for weapons, coal for goods
                weapons *= Resources.WeaponsMultiplier(resourceLines[nation.Id]);
                goods *= Resources.GoodsMultiplier(resourceLines[nation.Id]);

                int madeFood = (int)Math.Ceiling(food);
                int madeWater = (int)Math.Ceiling(water);
                int madeGoods = (int)Math.Ceiling(goods);
                int madeWeapons = (int)Math.Ceiling(weapons);

                int eats = (int)Math.Ceiling(eatsRations);
                int drinks = (int)Math.Ceiling(drinksRations);

                province.Food = madeFood;
                province.Water = madeWater;
                province.Goods = madeGoods;
                province.Weapons = madeWeapons;

                int foodGap = eats - madeFood;
                int waterGap = drinks - madeWater;
                if (foodGap > 0 || waterGap > 0)
                {
                    // a shortage bites now: people leave, the province gets restless
                    int loss = Math.Max(1, province.Population / 200 * ((foodGap > 0 ? 1 : 0) + (waterGap > 0 ? 1 : 0)));
                    province.Population = Math.Max(1, province.Population - loss);
                    // the bite is per province: a crowded province with little wealth behind it feels the shortage
                    // harder than a rich one, so unrest does not move in lockstep across the whole country
                    // three things the province knows about itself: how well supplied it is, how crowded it is for
                    // the wealth behind it, and how restless it already was - so unrest never moves in lockstep
                    int crowding = province.Wealth > 0 ? Math.Min(4, province.Population / Math.Max(1, province.Wealth) / 25) : 0;
                    int severity = config.ShortageUnrest + Math.Max(0, (100 - province.SupplyLevel) / 18) + crowding;
                    province.Unrest = (byte)Math.Min(100, province.Unrest + severity);
                    if (world.Tick % 12 == 0)
                        world.Events.Append(new SimEvent(world.Tick, EventType.ProvinceStarving, province.Controller, 0, province.Id, -1, loss, -1, Visibility.Public));
                }
                else
                {
                    // the month's growth is decided in Demography, which reads food, water, health, stability,
                    // jobs, war and emigration together; here the shortage case is the only local override
                    province.Unrest = (byte)Math.Max(0, province.Unrest - 1);
                }

                nation.Food += Math.Max(0, madeFood - eats);
                nation.Water += Math.Max(0, madeWater - drinks);
                nation.Goods += madeGoods;
                nation.Weapons += madeWeapons;

                // surplus goods and trade are what pays for the state beyond the tax roll
                double revenue = madeGoods * config.GoodsValuePerUnit * (1.0 + trade);
                nation.Treasury += (int)Math.Round(revenue);
                if (tax > 0) nation.Treasury += (int)Math.Round(province.Wealth * tax);
            }

            // the army draws on the weapons the nation actually has
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated) continue;
                int need = 0;
                for (int a = 0; a < world.Armies.Count; a++)
                    if (world.Armies[a].Nation == nation.Id) need += Math.Max(1, world.Armies[a].Strength / 40);
                if (need <= 0) continue;
                if (nation.Weapons >= need) { nation.Weapons -= need; continue; }
                // short of weapons: the armies wither until the industry catches up
                for (int a = 0; a < world.Armies.Count; a++)
                {
                    Army army = world.Armies[a];
                    if (army.Nation != nation.Id) continue;
                    army.Strength = Math.Max(1, army.Strength - Math.Max(1, army.Strength / 50));
                }
                nation.Weapons = 0;
            }
        }

        /// <summary>How much water a province actually makes in a month, in rations: its own supply, its water
        /// works, and the dam that either waters it or holds the river back from it.</summary>
        public static double WaterOutput(Simulation simulation, ProvinceState province)
        {
            SimulationConfig config = simulation.Config;
            double drinks = Math.Max(1.0, province.Population / (double)config.PeoplePerWaterUnit);
            double water = drinks * config.WaterSelfSufficiency;
            BuildingSpec spec = Buildings.Of((BuildingKind)province.Building);
            if (spec != null) water *= 1.0 + spec.Water;
            if (province.Building == (byte)BuildingKind.Dam && province.BuildProgress >= 100) water *= DamOwnBonus;
            else if (HasFinishedDamNextDoor(simulation, province)) water *= DamNeighbourCost;
            return water;
        }

        /// <summary>A dam waters the province it stands in.</summary>
        public const double DamOwnBonus = 1.6;
        /// <summary>...and takes a little from the provinces next to it: that is the argument a river makes.</summary>
        public const double DamNeighbourCost = 0.92;

        public static bool HasFinishedDamNextDoor(Simulation simulation, ProvinceState province)
        {
            if (simulation.Map == null) return false;
            int[] neighbours = simulation.Map.Neighbors(province.Id);
            for (int i = 0; i < neighbours.Length; i++)
            {
                ProvinceState next = simulation.World.Provinces[neighbours[i]];
                if (next.Building != (byte)BuildingKind.Dam) continue;
                if (next.BuildProgress >= 100) return true;
            }
            return false;
        }

        private static void AdvanceConstruction(Simulation simulation, ProvinceState province)
        {
            if (province.Building == 0) return;
            if (province.BuildProgress >= 100) return;
            BuildingSpec spec = Buildings.Of((BuildingKind)province.Building);
            int months = spec == null ? 4 : Math.Max(1, spec.Months);
            province.BuildProgress = (byte)Math.Min(100, province.BuildProgress + (byte)Math.Max(1, (int)Math.Ceiling(100.0 / months)));
            if (province.BuildProgress >= 100)
            {
                if (spec != null && spec.Defense > 0)
                    province.Fortification = (byte)Math.Min(10, province.Fortification + spec.Defense);
                simulation.World.Events.Append(new SimEvent(simulation.World.Tick, EventType.BuildingCompleted, province.Controller, 0,
                    province.Id, -1, province.Building, -1, Visibility.Public));
            }
        }
    }
}
