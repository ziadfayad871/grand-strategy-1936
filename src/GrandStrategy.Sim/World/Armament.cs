using System;

namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// Tanks and aircraft: what they cost, how many one army can hold, and the industry a nation needs before it
    /// can field them at all. Kept in one place so the engine and the screen agree on the numbers.
    /// </summary>
    public static class Armament
    {
        public const int TankCost = 45;
        public const int PlaneCost = 90;
        public const int MaxTanks = 40;
        public const int MaxPlanes = 20;

        public static bool HasMilitaryIndustry(WorldState world, byte nation)
        {
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != nation) continue;
                if (province.Building == (byte)Economy.BuildingKind.MilitaryIndustry) return true;
            }
            return false;
        }

        public static string Explain(bool tanks)
        {
            return tanks
                ? "One tank: +2% army strength, needs a military factory"
                : "One plane: +5% army strength, needs a military factory";
        }
    }
}
