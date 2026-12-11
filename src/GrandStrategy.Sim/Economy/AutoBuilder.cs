using System;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>
    /// The machine plays the economy for a player who has handed the game over. It never touches the reserve: a
    /// nation that cannot pay its army is worse off than one with fewer factories, so the treasury floor comes first
    /// and every choice it makes is written into the campaign book where the player can see it.
    /// </summary>
    public static class AutoBuilder
    {
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                if (nation.IsDefeated || !nation.AutoBuild) continue;
                int floor = Math.Max(0, nation.AutoBuildReserve);
                if (nation.Treasury - floor < 40) continue;

                int worstProvince = -1;
                BuildingKind worstKind = BuildingKind.None;
                double worstGap = 0;
                for (int p = 0; p < world.Provinces.Length; p++)
                {
                    ProvinceState province = world.Provinces[p];
                    if (province.Controller != nation.Id) continue;
                    if (province.Building != 0 && province.BuildProgress < 100) continue;   // already building
                    double eats = province.Population / (double)simulation.Config.PeoplePerFoodUnit;
                    double drinks = province.Population / (double)simulation.Config.PeoplePerWaterUnit;
                    double foodGap = eats - province.Food;
                    double waterGap = drinks - province.Water;
                    if (foodGap > worstGap) { worstGap = foodGap; worstProvince = p; worstKind = BuildingKind.Farm; }
                    if (waterGap > worstGap) { worstGap = waterGap; worstProvince = p; worstKind = BuildingKind.WaterWorks; }
                }
                if (worstProvince < 0) continue;

                BuildingSpec spec = Buildings.Of(worstKind);
                if (spec == null || nation.Treasury - floor < spec.Cost) continue;
                ProvinceState target = world.Provinces[worstProvince];
                target.Building = (byte)worstKind;
                target.BuildProgress = 0;
                nation.Treasury -= spec.Cost;
                world.Events.Append(new SimEvent(world.Tick, EventType.BuildingStarted, nation.Id, 0, worstProvince, -1,
                    (int)worstKind, -1, Visibility.Player(nation.Id)));
            }
        }
    }
}
