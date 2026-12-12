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
        /// <summary>Diagnostic split of the last recalculation, in milliseconds, in the order of the phases below.
        /// Only the perf probe reads it; it is not simulation state.</summary>
        public static readonly double[] PhaseMs = new double[5];
        public static int PhaseCalls;

        public static void Recalculate(Simulation simulation)
        {
            WorldState world = simulation.World;
            int count = world.Provinces.Length;
            long t0 = System.Diagnostics.Stopwatch.GetTimestamp();
            if (world.SupplyDistance.Length != count) world.SupplyDistance = new int[count];
            Array.Fill(world.SupplyDistance, -1);
            long t1 = System.Diagnostics.Stopwatch.GetTimestamp();

            SimulationConfig config = simulation.Config;
            int[] queue = new int[count];
            for (int nationId = 1; nationId < world.Nations.Length; nationId++)
            {
                NationState nation = world.Nations[nationId];
                if (nation.IsDefeated) continue;
                int head = 0, tail = 0;
                bool hasSource = false;
                int capital = nation.CapitalProvince;
                if (capital >= 0 && world.Provinces[capital].Controller == nationId)
                {
                    queue[tail++] = capital;
                    world.SupplyDistance[capital] = 0;
                    hasSource = true;
                }

                // a base is a supply source of its own: the capital falling does not cut a nation that still
                // holds one, and a naval base throws a lane to the owner's own coast without holding the sea
                for (int b = 0; b < world.Bases.Count; b++)
                {
                    MilitaryBase held = world.Bases[b];
                    if (held.Owner != nationId) continue;
                    int baseProvince = held.ProvinceId;
                    if (baseProvince < 0 || baseProvince >= count) continue;
                    if (world.SupplyDistance[baseProvince] >= 0) continue;
                    byte controller = world.Provinces[baseProvince].Controller;
                    if (controller != nationId && controller != held.Host) continue;
                    world.SupplyDistance[baseProvince] = 0;
                    queue[tail++] = baseProvince;
                    hasSource = true;
                    if (held.Kind == BaseKind.Naval)
                    {
                        List<int> reach = BaseSystem.NavalReach(simulation, baseProvince, (byte)nationId);
                        for (int r = 0; r < reach.Count; r++)
                        {
                            int lane = reach[r];
                            if (world.SupplyDistance[lane] >= 0) continue;
                            world.SupplyDistance[lane] = BaseSystem.NavalSeedDistance;
                            queue[tail++] = lane;
                        }
                    }
                }

                if (!hasSource) continue;
                // the research bonus cannot change inside a recalculation, so it is read once per nation, not per
                // province the walk reaches
                int maxHops = config.MaxSupplyHops + GrandStrategy.Sim.Science.ResearchSystem.ExtraSupplyHops(world, (byte)nationId);
                while (head < tail)
                {
                    int current = queue[head++];
                    int distance = world.SupplyDistance[current];
                    if (distance >= maxHops) continue;

                    int neighbourCount = simulation.Map.NeighborCount(current);
                    for (int i = 0; i < neighbourCount; i++)
                    {
                        int next = simulation.Map.NeighborAt(current, i);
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

            long t2 = System.Diagnostics.Stopwatch.GetTimestamp();
            // enemy interdiction is worked out once per recalculation, not once per province: a breadth-first
            // walk from each wing marks the ground it covers, and the level loop below only reads the result
            int[] interdiction = new int[count];
            // one marks/depth pair for every wing, stamped per wing, so a wing costs its own walk and not three
            // passes over every province on the map
            int[] marks = new int[count];
            int[] depth = new int[count];
            int generation = 0;
            for (int w = 0; w < world.AirWings.Count; w++)
            {
                AirWing wing = world.AirWings[w];
                if (wing.Planes <= 0 || wing.Mission != AirMission.Interdiction) continue;
                int head = 0, tail = 0;
                generation++;
                queue[tail++] = wing.ProvinceId;
                marks[wing.ProvinceId] = generation;
                depth[wing.ProvinceId] = 0;
                while (head < tail)
                {
                    int current = queue[head++];
                    int d = depth[current];
                    if (d >= AirSystem.ReachHops) continue;
                    int aroundCount = simulation.Map.NeighborCount(current);
                    for (int n = 0; n < aroundCount; n++)
                    {
                        int next = simulation.Map.NeighborAt(current, n);
                        if (marks[next] == generation) continue;
                        marks[next] = generation;
                        depth[next] = d + 1;
                        queue[tail++] = next;
                    }
                }
                // the walk already visited exactly the marked provinces, so the queue is the set to mark
                for (int q = 0; q < tail; q++)
                {
                    int m = queue[q];
                    byte controller = world.Provinces[m].Controller;
                    if (controller == 0 || controller == wing.Nation) continue;
                    NationState owner = world.Nation(controller);
                    if (owner == null || !owner.IsAtWarWith(wing.Nation)) continue;
                    interdiction[m] = AirSystem.InterdictionSupplyCut;
                }
            }

            long t3 = System.Diagnostics.Stopwatch.GetTimestamp();
            // a blockade at the coast is a supply problem for the whole country, not only a tax problem
            double[] blockade = new double[world.Nations.Length];
            int[] blockaders = new int[world.Nations.Length];
            int[] escorts = new int[world.Nations.Length];
            for (int f = 0; f < world.Fleets.Count; f++)
            {
                Fleet fleet = world.Fleets[f];
                if (fleet.Ships <= 0) continue;
                if (fleet.Mission == FleetMission.Escort) { escorts[fleet.Nation]++; continue; }
                if (fleet.Mission != FleetMission.Blockade) continue;
                if (fleet.ProvinceId < 0 || fleet.ProvinceId >= count) continue;
                byte held = world.Provinces[fleet.ProvinceId].Controller;
                if (held == 0 || held == fleet.Nation) continue;
                NationState coast = world.Nation(held);
                if (coast == null || !coast.IsAtWarWith(fleet.Nation)) continue;
                blockaders[held]++;
            }
            for (int n = 1; n < world.Nations.Length; n++)
            {
                if (blockaders[n] == 0) { blockade[n] = 1.0; continue; }
                int percent = blockaders[n] * NavySystem.BlockadePercentPerFleet - escorts[n] * NavySystem.EscortReliefPercent;
                if (percent < 0) percent = 0;
                if (percent > NavySystem.MaxBlockadePercent) percent = NavySystem.MaxBlockadePercent;
                blockade[n] = 1.0 - percent / 100.0;
            }
            for (int i = 0; i < count; i++)
            {
                int distance = world.SupplyDistance[i];
                if (distance >= 0 && world.Provinces[i].Controller != 0)
                    distance += interdiction[i] / 10;
                byte level;
                if (distance < 0) level = 0;
                else
                {
                    int computed = 100 - distance * config.SupplyLossPerHop;
                    level = (byte)(computed < 10 ? 10 : (computed > 100 ? 100 : computed));
                }
                ProvinceState province = world.Provinces[i];
                byte heldBy = province.Controller;
                if (heldBy != 0 && blockade[heldBy] < 1.0 && level > 10)
                {
                    int starved = (int)(level * blockade[heldBy]);
                    level = (byte)(starved < 10 ? 10 : starved);
                }
                bool wasCut = province.SupplyLevel == 0 && province.Controller != 0;
                province.SupplyLevel = level;
                if (wasCut && level > 0)
                    world.Events.Append(new SimEvent(world.Tick, EventType.SupplyRestored, province.Controller, 0, i, -1, level, -1, Visibility.Public));
                else if (!wasCut && level == 0 && province.Controller != 0 && province.Owner == province.Controller)
                    world.Events.Append(new SimEvent(world.Tick, EventType.SupplyCut, province.Controller, 0, i, -1, 0, -1, Visibility.Public));
            }

            long t4 = System.Diagnostics.Stopwatch.GetTimestamp();
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                ProvinceState province = world.Provinces[army.ProvinceId];
                army.Supply = province.SupplyLevel;
            }
            long t5 = System.Diagnostics.Stopwatch.GetTimestamp();
            double scale = 1000.0 / System.Diagnostics.Stopwatch.Frequency;
            PhaseMs[0] += (t1 - t0) * scale;
            PhaseMs[1] += (t2 - t1) * scale;
            PhaseMs[2] += (t3 - t2) * scale;
            PhaseMs[3] += (t4 - t3) * scale;
            PhaseMs[4] += (t5 - t4) * scale;
            PhaseCalls++;
        }

        /// <summary>True when the province has no line back to its controller's capital.</summary>
        public static bool IsCutOff(WorldState world, int provinceId)
        {
            return world.SupplyDistance.Length > provinceId && world.SupplyDistance[provinceId] < 0;
        }
    }
}
