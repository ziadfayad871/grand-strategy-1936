using System;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Engine
{
    /// <summary>
    /// Builds the 1 January 1936 world from the map file. Everything here is derived from the map and the
    /// configuration, so the same seed always produces the same starting world.
    /// </summary>
    public static class WorldFactory
    {
        public static WorldState Create(ProvinceMap map, ulong seed, SimulationConfig config, byte playerNation)
        {
            if (map == null) throw new ArgumentNullException(nameof(map));
            DeterministicRandom rng = new DeterministicRandom(seed == 0 ? 1 : seed);

            WorldState world = new WorldState { Seed = seed, Tick = 0, RngState = rng.State };
            world.Nations = new NationState[map.Nations.Length];
            world.ResizeRelations();
            for (int i = 0; i < map.Nations.Length; i++)
            {
                NationDefinition definition = map.Nations[i];
                NationState nation = new NationState
                {
                    Id = (byte)i,
                    Tag = definition.Tag,
                    Name = definition.Name,
                    NameArabic = definition.NameArabic,
                    CapitalProvince = definition.CapitalProvince,
                    Treasury = i == 0 ? 0 : config.StartingTreasury,
                    Manpower = i == 0 ? 0 : config.StartingManpower,
                    Stability = 70,
                    WarExhaustion = 0,
                    TaxRate = 30,
                    Goal = ScenarioGoal.None
                };
                if (i != 0)
                {
                    // personality is seeded, not authored: same seed, same nations, same tempers
                    nation.Weights = new NationWeights(
                        0.15 + rng.NextDouble() * 0.75,
                        0.15 + rng.NextDouble() * 0.75,
                        0.10 + rng.NextDouble() * 0.70,
                        0.05 + rng.NextDouble() * 0.70);
                }
                world.Nations[i] = nation;
            }

            world.Provinces = new ProvinceState[map.ProvinceCount];
            for (int i = 0; i < map.ProvinceCount; i++)
            {
                ProvinceDefinition definition = map.Provinces[i];
                // the map carries the real population, split from the country's published total; the area estimate
                // is only the fallback for a province whose country the demography sources do not cover
                int population = definition.Population > 0
                    ? definition.Population
                    : (int)Math.Round(definition.AreaDeg2 * config.PopulationPerSquareDegree);
                if (population < config.MinProvincePopulation) population = config.MinProvincePopulation;
                if (population > config.MaxProvincePopulation) population = config.MaxProvincePopulation;
                world.Provinces[i] = new ProvinceState
                {
                    Id = i,
                    NameArabic = string.IsNullOrEmpty(definition.NameArabic) ? definition.Name : definition.NameArabic,
                    Name = string.IsNullOrEmpty(definition.Name) ? definition.NameArabic : definition.Name,
                    Owner = definition.NationId,
                    Controller = definition.NationId,
                    Fortification = 0,
                    Unrest = 0,
                    SupplyLevel = 100,
                    Population = population,
                    Wealth = Math.Max(1, population / 120),
                    OccupiedSince = -1,
                    OccupiedFrom = 255,
                    Religion = definition.Religion == null ? new byte[GrandStrategy.Sim.Map.ReligionSlot.Count] : (byte[])definition.Religion.Clone()
                };
            }

            world.Alliances = Alliances.Build(map);
            world.Bases = BaseSystem.Seed(map, world);
            world.NextBaseId = world.Bases.Count + 1;
            world.Organizations = Organizations.Build(map);
            world.RecalculateStateReligions();
            // schools and hospitals start at the country's own 1936 figures
            GrandStrategy.Sim.World.Society.Seed(world);
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState nation = world.Nations[i];
                for (int m = 0; m < Ministries.Count; m++)
                    nation.Ministers[m] = new Minister((byte)(25 + rng.NextUInt() % 60), (byte)(35 + rng.NextUInt() % 60));
                // the machines run their own economy and their own building programme; a world where only the
                // player builds is a world standing still
                if (i != playerNation) nation.AutoBuild = true;
                int capital = nation.CapitalProvince;
                if (capital < 0) continue;
                world.Provinces[capital].IsCapital = true;
                world.Provinces[capital].Fortification = 3;
                int provinceCount = world.CountProvincesOf((byte)i);
                int strength = config.StartingArmyStrength + provinceCount / config.StartingArmyPerProvinces;
                Army army = new Army
                {
                    Id = world.NextArmyId++,
                    Nation = (byte)i,
                    ProvinceId = capital,
                    Strength = strength,
                    Morale = 80,
                    Supply = 100,
                    Stance = ArmyStance.Defensive,
                    MoveTarget = -1,
                    GeneralId = -1,
                    Fuel = Army.FuelCapacity,
                    CreatedTick = 0
                };
                world.Armies.Add(army);
                nation.ArmyIds.Add(army.Id);
            }

            for (int i = 1; i < world.Nations.Length; i++)
            {
                GeneralFactory.CreateFor(world, world.Nations[i], rng, 2);
                GrandStrategy.Sim.Politics.ElectionSystem.Seed(world, world.Nations[i], rng);
            }

            world.PlayerNation = playerNation < world.Nations.Length ? playerNation : (byte)0;
            world.RngState = rng.State;
            world.Events.Append(new SimEvent(0, EventType.SimulationStarted, world.PlayerNation, 0, -1, -1,
                map.ProvinceCount, -1, Visibility.Public));
            return world;
        }
    }
}
