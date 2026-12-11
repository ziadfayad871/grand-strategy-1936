using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Military
{
    /// <summary>
    /// Supply is a breadth-first walk from each nation's capital through the ground it controls, with short
    /// sea hops between its own coasts. Cut the corridor and everything past the cut loses supply, which is
    /// what makes a war turn on a single province instead of on total army size.
    /// </summary>
    public static class SupplySystem
    {
        public static void Recalculate(Simulation simulation)
        {
            WorldState world = simulation.World;
            int count = world.Provinces.Length;
            if (world.SupplyDistance.Length != count) world.SupplyDistance = new int[count];
            for (int i = 0; i < count; i++) world.SupplyDistance[i] = -1;

            SimulationConfig config = simulation.Config;
            int[] queue = new int[count];
            for (int nationId = 1; nationId < world.Nations.Length; nationId++)
            {
                NationState nation = world.Nations[nationId];
                if (nation.IsDefeated) continue;
                int capital = nation.CapitalProvince;
                if (capital < 0) continue;
                ProvinceState capitalState = world.Provinces[capital];
                if (capitalState.Controller != nationId) continue;

                int head = 0, tail = 0;
                queue[tail++] = capital;
                world.SupplyDistance[capital] = 0;
                while (head < tail)
                {
                    int current = queue[head++];
                    int distance = world.SupplyDistance[current];
                    if (distance >= config.MaxSupplyHops) continue;

                    int[] neighbours = simulation.Map.Neighbors(current);
                    for (int i = 0; i < neighbours.Length; i++)
                    {
                        int next = neighbours[i];
                        if (world.Provinces[next].Controller != nationId) continue;
                        if (world.SupplyDistance[next] >= 0) continue;
                        world.SupplyDistance[next] = distance + 1;
                        queue[tail++] = next;
                    }

                    SeaRoutes sea = simulation.Sea;
                    int links = sea.Count(current);
                    for (int i = 0; i < links; i++)
                    {
                        int next = sea.At(current, i);
                        if (world.Provinces[next].Controller != nationId) continue;
                        if (world.SupplyDistance[next] >= 0) continue;
                        world.SupplyDistance[next] = distance + 3; // a sea hop costs more than a land hop
                        queue[tail++] = next;
                    }
                }
            }

            for (int i = 0; i < count; i++)
            {
                int distance = world.SupplyDistance[i];
                byte level;
                if (distance < 0) level = 0;
                else
                {
                    int computed = 100 - distance * config.SupplyLossPerHop;
                    level = (byte)(computed < 10 ? 10 : (computed > 100 ? 100 : computed));
                }
                ProvinceState province = world.Provinces[i];
                bool wasCut = province.SupplyLevel == 0 && province.Controller != 0;
                province.SupplyLevel = level;
                if (wasCut && level > 0)
                    world.Events.Append(new SimEvent(world.Tick, EventType.SupplyRestored, province.Controller, 0, i, -1, level, -1, Visibility.Public));
                else if (!wasCut && level == 0 && province.Controller != 0 && province.Owner == province.Controller)
                    world.Events.Append(new SimEvent(world.Tick, EventType.SupplyCut, province.Controller, 0, i, -1, 0, -1, Visibility.Public));
            }

            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                ProvinceState province = world.Provinces[army.ProvinceId];
                army.Supply = province.SupplyLevel;
            }
        }

        /// <summary>True when the province has no line back to its controller's capital.</summary>
        public static bool IsCutOff(WorldState world, int provinceId)
        {
            return world.SupplyDistance.Length > provinceId && world.SupplyDistance[provinceId] < 0;
        }
    }
}
