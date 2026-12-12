using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Military
{
    /// <summary>A saved defensive line on the game board. The planner assigns idle units to its marked tiles.</summary>
    public static class FrontSystem
    {
        public const int MaxTiles = 8;

        public static bool IsBorder(Simulation sim, byte nation, int tile)
        {
            if (tile < 0 || tile >= sim.World.Provinces.Length || sim.World.Provinces[tile].Controller != nation) return false;
            foreach (int neighbour in sim.Map.Neighbors(tile))
            {
                byte other = sim.World.Provinces[neighbour].Controller;
                if (other != 0 && other != nation) return true;
            }
            return false;
        }

        public static CommandResult Edit(Simulation sim, SimCommand command, NationState nation)
        {
            var line = nation.FrontTiles;
            if (command.Type == CommandType.AddFrontTile)
            {
                int tile = command.ProvinceId;
                if (!IsBorder(sim, nation.Id, tile) || line.Count >= MaxTiles || line.Contains(tile) ||
                    (line.Count != 0 && !sim.Map.AreAdjacent(line[line.Count - 1], tile)))
                    return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                line.Add(tile);
            }
            else if (command.Type == CommandType.ActivateFront)
            {
                if (line.Count == 0) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
                foreach (int tile in line)
                    if (!IsBorder(sim, nation.Id, tile)) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
                nation.FrontActive = true;
                Dispatch(sim, nation);
                return new CommandResult(CommandOutcome.Accepted, command);
            }
            else line.Clear();
            foreach (Army army in sim.World.Armies) if (army.Nation == nation.Id) army.FrontTile = -1;
            nation.FrontActive = false;
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public static void Tick(Simulation sim)
        {
            foreach (NationState nation in sim.World.Nations)
                if (nation != null && nation.FrontActive) Dispatch(sim, nation);
        }

        public static int Covered(WorldState world, NationState nation)
        {
            var held = new HashSet<int>();
            foreach (Army army in world.Armies)
                if (army.Nation == nation.Id && !army.IsMoving && nation.FrontTiles.Contains(army.ProvinceId) &&
                    army.ProvinceId >= 0 && army.ProvinceId < world.Provinces.Length && world.Provinces[army.ProvinceId].Controller == nation.Id) held.Add(army.ProvinceId);
            return held.Count;
        }

        private static void Dispatch(Simulation sim, NationState nation)
        {
            WorldState world = sim.World;
            var used = new HashSet<int>();
            var reserved = new HashSet<int>();
            foreach (Army army in world.Armies)
            {
                if (army.Nation != nation.Id) continue;
                if (army.FrontTile >= 0 && (!nation.FrontTiles.Contains(army.FrontTile) ||
                    !IsBorder(sim, nation.Id, army.FrontTile) || !reserved.Add(army.FrontTile))) army.FrontTile = -1;
                if (army.FrontTile >= 0) used.Add(army.Id);
            }
            foreach (Army army in world.Armies)
                if (army.Nation == nation.Id && !army.IsMoving && army.FrontTile < 0 &&
                    nation.FrontTiles.Contains(army.ProvinceId) && IsBorder(sim, nation.Id, army.ProvinceId) && reserved.Add(army.ProvinceId))
                { army.FrontTile = army.ProvinceId; used.Add(army.Id); }
            foreach (int tile in nation.FrontTiles)
            {
                if (!IsBorder(sim, nation.Id, tile)) continue;
                Army assigned = world.Armies.Find(a => a.Nation == nation.Id && a.FrontTile == tile);
                if (assigned != null && (assigned.IsMoving || assigned.ProvinceId == tile)) continue;
                // Search inward from the marked tile through controlled tiles only. Distances choose a unit;
                // the actual move still uses the ordinary command, so refusal and movement rules are shared.
                var next = new int[world.Provinces.Length];
                var distance = new int[next.Length];
                for (int i = 0; i < next.Length; i++) distance[i] = -1;
                var queue = new Queue<int>();
                distance[tile] = 0;
                queue.Enqueue(tile);
                while (queue.Count > 0)
                {
                    int p = queue.Dequeue();
                    foreach (int n in sim.Map.Neighbors(p))
                    {
                        if (distance[n] >= 0 || world.Provinces[n].Controller != nation.Id) continue;
                        distance[n] = distance[p] + 1;
                        next[n] = p;
                        queue.Enqueue(n);
                    }
                }
                var available = new List<Army>();
                foreach (Army army in world.Armies)
                    if (army.Nation == nation.Id && !army.IsMoving && (assigned == army || (assigned == null && !used.Contains(army.Id))) &&
                        army.ProvinceId >= 0 && army.ProvinceId < distance.Length && distance[army.ProvinceId] > 0 &&
                        army.Fuel >= MovementSystem.PriceOf(army, Math.Max(1, sim.Config.FuelPerProvince))) available.Add(army);
                available.Sort((a,b) => distance[a.ProvinceId] != distance[b.ProvinceId] ?
                    distance[a.ProvinceId].CompareTo(distance[b.ProvinceId]) : a.Id.CompareTo(b.Id));
                foreach (Army army in available)
                {
                    if (!sim.Apply(new SimCommand(CommandType.MoveArmy, nation.Id, world.Tick,
                        provinceId: next[army.ProvinceId], armyId: army.Id)).Accepted) continue;
                    army.FrontTile = tile;
                    used.Add(army.Id);
                    break;
                }
            }
        }
    }
}
