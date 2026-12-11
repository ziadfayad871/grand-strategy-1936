using System;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;

namespace GrandStrategy.Sim.Tests
{
    /// <summary>The map is large, so it is loaded once for the whole test run.</summary>
    public static class SimFixture
    {
        private static readonly Lazy<ProvinceMap> Loaded = new Lazy<ProvinceMap>(() => ProvinceMap.Load(RepoPaths.MapFile));

        public static ProvinceMap Map { get { return Loaded.Value; } }

        public static Simulation NewSimulation(ulong seed = 1936, byte playerNation = 1)
        {
            return Simulation.CreateNew(Map, seed, new SimulationConfig(), playerNation);
        }

        public static byte NationByTag(ProvinceMap map, string tag)
        {
            int index = map.FindNationByTag(tag);
            if (index < 0) throw new InvalidOperationException("no nation " + tag);
            return (byte)index;
        }
    }
}

namespace GrandStrategy.Sim.Tests
{
    public static class SimFixtureHelpers
    {
        /// <summary>A province of the given nation with a neighbour owned by the same nation.</summary>
        public static bool TryFindInternalBorder(ProvinceMap map, World.WorldState world, out int from, out int to, out byte nation)
        {
            for (int i = 1; i < world.Nations.Length; i++)
            {
                int capital = world.Nations[i].CapitalProvince;
                if (capital < 0) continue;
                int[] neighbours = map.Neighbors(capital);
                for (int k = 0; k < neighbours.Length; k++)
                {
                    if (world.Provinces[neighbours[k]].Controller != i) continue;
                    from = capital;
                    to = neighbours[k];
                    nation = (byte)i;
                    return true;
                }
            }
            from = to = -1;
            nation = 0;
            return false;
        }

        /// <summary>Two adjacent provinces held by different nations.</summary>
        public static bool TryFindForeignBorder(ProvinceMap map, World.WorldState world, out int aProvince, out int bProvince, out byte a, out byte b)
        {
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                byte owner = world.Provinces[p].Controller;
                if (owner == 0) continue;
                int[] neighbours = map.Neighbors(p);
                for (int k = 0; k < neighbours.Length; k++)
                {
                    byte other = world.Provinces[neighbours[k]].Controller;
                    if (other == 0 || other == owner) continue;
                    aProvince = p;
                    bProvince = neighbours[k];
                    a = owner;
                    b = other;
                    return true;
                }
            }
            aProvince = bProvince = -1;
            a = b = 0;
            return false;
        }
    }
}
