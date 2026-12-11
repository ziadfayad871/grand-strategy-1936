using System;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Engine
{
    /// <summary>
    /// Religion as a pressure, not a decoration: a province whose people mostly follow a faith other than the
    /// ruling nation's own faith grows restless, and the more one-sided that province is the harder it holds.
    /// The numbers come from the map's real per-province shares, so the pressure falls where the sources say the
    /// population actually is.
    /// </summary>
    public static class ReligionSystem
    {
        /// <summary>The faith with the largest share of a province's people, or -1 when the sources have no
        /// breakdown for it.</summary>
        public static int Dominant(ProvinceState province)
        {
            if (province == null || province.Religion == null) return -1;
            int best = -1;
            int bestShare = 0;
            for (int slot = 0; slot < province.Religion.Length; slot++)
                if (province.Religion[slot] > bestShare) { bestShare = province.Religion[slot]; best = slot; }
            return bestShare > 0 ? best : -1;
        }

        public static int Total(ProvinceState province)
        {
            if (province == null || province.Religion == null) return 0;
            int total = 0;
            for (int slot = 0; slot < province.Religion.Length; slot++) total += province.Religion[slot];
            return total;
        }

        /// <summary>How far this province is from its ruler's faith, 0 when it matches or the data is missing.
        /// A province that is 60% or more of another faith resists harder than a mixed one.</summary>
        public static int Pressure(ProvinceState province, byte stateReligion)
        {
            int dominant = Dominant(province);
            if (dominant < 0 || dominant == stateReligion) return 0;
            int total = Total(province);
            if (total <= 0) return 0;
            int share = (province.Religion[dominant] * 100) / total;
            return share >= 60 ? 2 : 1;
        }

        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                NationState ruler = world.Nation(province.Controller);
                if (ruler == null || ruler.IsDefeated) continue;
                int pressure = Pressure(province, ruler.StateReligion);
                if (pressure <= 0) continue;
                province.Unrest = (byte)Math.Min(100, province.Unrest + pressure);
            }
        }
    }
}
