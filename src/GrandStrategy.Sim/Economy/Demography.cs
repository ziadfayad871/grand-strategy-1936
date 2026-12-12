using System;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>Why a province's population moved. The first reason that dominates is the one the screen shows.</summary>
    public static class GrowthReason
    {
        public const byte None = 0;
        public const byte Food = 1;
        public const byte Water = 2;
        public const byte Health = 3;
        public const byte Stability = 4;
        public const byte Jobs = 5;
        public const byte War = 6;
        public const byte Emigration = 7;

        public static string LabelEn(byte reason)
        {
            switch (reason)
            {
                case Food: return "food";
                case Water: return "water";
                case Health: return "health";
                case Stability: return "stability";
                case Jobs: return "jobs";
                case War: return "war deaths";
                case Emigration: return "emigration";
                default: return "steady";
            }
        }
    }

    /// <summary>
    /// Population is not a flat rate. Every month a province grows or shrinks from five things it can feel: enough
    /// food, enough water, health, how steady the country is, and whether there is work. On top of that a war kills
    /// and empties, and a province with no order loses people to its neighbours.
    ///
    /// The result is kept on the province as a monthly rate in per mille plus the reason that dominated, so the
    /// province screen can say why the number moved instead of only that it did.
    /// </summary>
    public static class Demography
    {
        public const int BaseGrowthPermille = 2;      // a quiet, fed, healthy province grows 0.2% a month
        public const int MaxGrowthPermille = 12;
        public const int MaxLossPermille = 40;
        public const byte WarReason = GrowthReason.War;

        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            SimulationConfig config = simulation.Config;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Population <= 0) continue;
                NationState nation = world.Nation(province.Controller);
                if (nation == null || nation.IsDefeated) continue;

                // the five things a province feels, each as a signed per-mille contribution
                // a province always needs something to eat and to drink, whatever its size
                int needsFood = Math.Max(1, province.Population / config.PeoplePerFoodUnit);
                int needsWater = Math.Max(1, province.Population / config.PeoplePerWaterUnit);
                int food = province.Food >= needsFood ? 2 : -6;
                int water = province.Water >= needsWater ? 2 : -8;

                // health: the province's own hospitals, the country's calm, and how competent the interior minister is
                int health = (province.Health - 50) / 15 - 1 + (int)Math.Round(nation.Stability / 25.0) +
                             (int)Math.Round(GrandStrategy.Sim.World.Ministries.CompetenceMultiplier(nation.Ministers[2].Competence) * 2) - 2;

                int stability = nation.Stability >= 60 ? 2 : (nation.Stability >= 35 ? 0 : -4);
                int jobs = province.Goods >= Math.Max(1, province.Population / 4000) ? 2 : (province.Goods > 0 ? 0 : -2);

                int war = nation.AtWarWith.Count > 0 ? -(4 + nation.WarExhaustion / 10) : 0;
                int emigration = province.Unrest >= 50 ? -(province.Unrest / 8) : 0;

                int total = BaseGrowthPermille + food + water + health + stability + jobs + war + emigration;
                if (total > MaxGrowthPermille) total = MaxGrowthPermille;
                if (total < -MaxLossPermille) total = -MaxLossPermille;

                province.GrowthPermille = (sbyte)total;
                province.GrowthReason = Dominant(food, water, health, stability, jobs, war, emigration);

                long delta = province.Population * (long)total / 1000;
                if (delta == 0 && total > 0) delta = 1;
                if (delta == 0 && total < 0) delta = -1;
                long next = province.Population + delta;
                if (next < 1) next = 1;
                if (next > config.MaxProvincePopulation) next = config.MaxProvincePopulation;
                province.Population = (int)next;

                // a province losing people to hunger or war turns restless, a growing one settles
                if (total < 0) province.Unrest = (byte)Math.Min(100, province.Unrest + 1);
                else if (total > 3) province.Unrest = (byte)Math.Max(0, province.Unrest - 1);
            }
        }

        private static byte Dominant(int food, int water, int health, int stability, int jobs, int war, int emigration)
        {
            int worst = 0;
            byte reason = GrowthReason.None;
            if (food < worst) { worst = food; reason = GrowthReason.Food; }
            if (water < worst) { worst = water; reason = GrowthReason.Water; }
            if (health < worst) { worst = health; reason = GrowthReason.Health; }
            if (stability < worst) { worst = stability; reason = GrowthReason.Stability; }
            if (jobs < worst) { worst = jobs; reason = GrowthReason.Jobs; }
            if (war < worst) { worst = war; reason = GrowthReason.War; }
            if (emigration < worst) { worst = emigration; reason = GrowthReason.Emigration; }
            if (reason == GrowthReason.None)
            {
                int best = 0;
                if (food > best) { best = food; reason = GrowthReason.Food; }
                if (water > best) { best = water; reason = GrowthReason.Water; }
                if (health > best) { best = health; reason = GrowthReason.Health; }
                if (stability > best) { best = stability; reason = GrowthReason.Stability; }
                if (jobs > best) { best = jobs; reason = GrowthReason.Jobs; }
            }
            return reason;
        }
    }
}
