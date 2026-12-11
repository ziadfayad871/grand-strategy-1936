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
        private static bool HasCivilianFactory(WorldState world, byte nation)
        {
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation) continue;
                if (province.Building == (byte)BuildingKind.CivilianFactory) return true;
            }
            return false;
        }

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
                // with food and water covered, the next thing a machine builds is industry: factories are what
                // pay for armour, aircraft and a nuclear programme later
                if (worstProvince < 0)
                {
                    int factoryHere = -1;
                    for (int p = 0; p < world.Provinces.Length && factoryHere < 0; p++)
                    {
                        ProvinceState province = world.Provinces[p];
                        if (province.Controller != nation.Id) continue;
                        if (province.Building != 0) continue;
                        if (province.Food <= 0 || province.Water <= 0) continue;
                        factoryHere = p;
                    }
                    if (factoryHere >= 0 && nation.Treasury - floor >= 90)
                    {
                        // once a nation has a civilian factory, the next one it wants is a military one: armour and
                        // aircraft need it, and a nation that cannot arm itself is a nation that only loses wars
                        BuildingSpec factory = Buildings.Of(HasCivilianFactory(world, nation.Id) &&
                                                           nation.Treasury - floor >= 140
                            ? BuildingKind.MilitaryIndustry
                            : BuildingKind.CivilianFactory);
                        if (factory != null && nation.Treasury - floor >= factory.Cost)
                        {
                            world.Provinces[factoryHere].Building = (byte)factory.Kind;
                            world.Provinces[factoryHere].BuildProgress = 0;
                            nation.Treasury -= factory.Cost;
                            world.Events.Append(new SimEvent(world.Tick, EventType.BuildingStarted, nation.Id, 0,
                                factoryHere, -1, (int)factory.Kind, -1, Visibility.Player(nation.Id)));
                        }
                    }
                    continue;
                }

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
