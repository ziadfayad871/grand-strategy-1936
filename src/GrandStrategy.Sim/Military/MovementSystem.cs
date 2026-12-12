using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;
using GrandStrategy.Sim.Map;

namespace GrandStrategy.Sim.Military
{
    /// <summary>
    /// Armies walk from province to province on a fixed progress counter, so a march takes the same number of
    /// ticks whether the player is watching or the world is catching up after an absence.
    /// </summary>
    public static class MovementSystem
    {
        /// <summary>What one province costs this army: a forced march burns twice the fuel for half the time.</summary>
        public static int PriceOf(Army army, int fuelPerProvince)
        {
            return army.FastPace ? fuelPerProvince * 2 : fuelPerProvince;
        }

        /// <summary>Halt where the army stands. The march is dropped, the ground under it is kept.</summary>
        public static CommandResult Stop(Simulation simulation, SimCommand command, byte actor)
        {
            Army army = simulation.World.ArmyById(command.ArmyId);
            if (army == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (army.Nation != actor) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            army.MoveTarget = -1;
            army.MoveProgress = 0;
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Normal or forced march, decided by the player and paid for in fuel.</summary>
        public static CommandResult SetPace(Simulation simulation, SimCommand command, byte actor)
        {
            Army army = simulation.World.ArmyById(command.ArmyId);
            if (army == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (army.Nation != actor) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            army.FastPace = command.Amount != 0;
            return new CommandResult(CommandOutcome.Accepted, command);
        }
        /// <summary>Whether a march takes the road's speed or walks the plain ground beside it.</summary>
        public static CommandResult SetRoads(Simulation simulation, SimCommand command, byte actor)
        {
            Army army = simulation.World.ArmyById(command.ArmyId);
            if (army == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (army.Nation != actor) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            army.UseRoads = command.Amount != 0;
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public static bool CanReach(Simulation simulation, int from, int to)
        {
            if (from == to) return false;
            if (simulation.Map.AreAdjacent(from, to)) return true;
            SeaRoutes sea = simulation.Sea;
            int links = sea.Count(from);
            for (int i = 0; i < links; i++) if (sea.At(from, i) == to) return true;
            return false;
        }

        public static bool MayEnter(WorldState world, byte actor, int target)
        {
            NationState nation = world.Nation(actor);
            if (nation == null || target < 0 || target >= world.Provinces.Length) return false;
            byte controller = world.Provinces[target].Controller;
            return controller == actor || nation.IsAtWarWith(controller);
        }

        public static void Tick(Simulation simulation)
        {
            WorldState world = simulation.World;
            int step = Math.Max(1, 100 / Math.Max(1, simulation.Config.BaseMoveTicksPerProvince));
            int fuelPerProvince = Math.Max(1, simulation.Config.FuelPerProvince);
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                if (!army.IsMoving)
                {
                    // standing on ground its own nation controls, an army fills its tank back up
                    ProvinceState here = army.ProvinceId >= 0 && army.ProvinceId < world.Provinces.Length ? world.Provinces[army.ProvinceId] : null;
                    bool ownGround = here != null && here.Controller == army.Nation;
                    if (ownGround || StanceSystem.RefuelsAnywhere(army.Stance))
                    {
                        if (army.Fuel < Army.FuelCapacity)
                            army.Fuel = Math.Min(Army.FuelCapacity, army.Fuel + Math.Max(0, simulation.Config.FuelRefillPerTick));
                    }
                    continue;
                }
                // A march loses its permissions when the destination changes hands or a peace is signed.
                if (!MayEnter(world, army.Nation, army.MoveTarget) || army.Fuel < PriceOf(army, fuelPerProvince))
                {
                    army.MoveTarget = -1;
                    army.MoveProgress = 0;
                    continue;
                }
                // roads and railways in the province the army is walking into get it there sooner
                int targetProvince = army.MoveTarget;
                double bonus = army.UseRoads && targetProvince >= 0 && targetProvince < world.Provinces.Length
                    ? GrandStrategy.Sim.Economy.Buildings.MovementBonus(world.Provinces[targetProvince].Building)
                    : 0;
                int speed = bonus <= 0 ? step : Math.Max(1, (int)Math.Round(step * (1.0 + bonus)));
                if (army.FastPace) speed = Math.Max(1, speed * 2);
                army.MoveProgress = (byte)Math.Min(100, army.MoveProgress + speed);
                if (army.MoveProgress < 100) continue;

                int target = army.MoveTarget;
                army.MoveTarget = -1;
                army.MoveProgress = 0;
                army.ProvinceId = target;
                army.Fuel = Math.Max(0, army.Fuel - PriceOf(army, fuelPerProvince));
                ProvinceState province = world.Provinces[target];
                army.Supply = province.SupplyLevel;
                world.Events.Append(new SimEvent(world.Tick, EventType.ArmyMoved, army.Nation, 0, target, army.Id,
                    army.Strength, -1, Visibility.Public));
            }
        }

        /// <summary>
        /// Where the army actually stands: its own province centre, walked toward the province it is entering by
        /// the progress it has made. A standing army sits on its centre. The map and the card read this one
        /// answer, so the marker and the coordinates can never disagree.
        /// </summary>
        public static bool PositionOf(Simulation simulation, Army army, out double lon, out double lat)
        {
            lon = 0;
            lat = 0;
            if (simulation == null || army == null) return false;
            ProvinceMap map = simulation.Map;
            int here = army.ProvinceId;
            if (here < 0 || here >= map.Provinces.Length) return false;
            ProvinceDefinition from = map.Provinces[here];
            lon = from.CenterLon;
            lat = from.CenterLat;
            int target = army.MoveTarget;
            if (target < 0 || target >= map.Provinces.Length) return true;
            ProvinceDefinition to = map.Provinces[target];
            double t = army.MoveProgress / 100.0;
            if (t <= 0) return true;
            if (t > 1) t = 1;
            lon = from.CenterLon + (to.CenterLon - from.CenterLon) * t;
            lat = from.CenterLat + (to.CenterLat - from.CenterLat) * t;
            return true;
        }

        /// <summary>First hop of a shortest path through provinces this army may enter. -1 when no path exists.</summary>
        public static int NextHopToward(Simulation simulation, byte nation, int from, int target, int maxNodes)
        {
            if (from == target) return -1;
            WorldState world = simulation.World;
            int count = world.Provinces.Length;
            int[] previous = new int[count];
            for (int i = 0; i < count; i++) previous[i] = -2;
            int[] queue = new int[count];
            int head = 0, tail = 0;
            queue[tail++] = from;
            previous[from] = -1;
            int visited = 0;
            bool found = false;
            while (head < tail && visited < maxNodes)
            {
                int current = queue[head++];
                visited++;
                if (current == target) { found = true; break; }
                int[] neighbours = simulation.Map.Neighbors(current);
                for (int i = 0; i < neighbours.Length; i++)
                {
                    int next = neighbours[i];
                    if (previous[next] != -2) continue;
                    ProvinceState province = world.Provinces[next];
                    // The province being attacked is impassable by the rule below (we are at war with its
                    // controller), which made the search unable to reach any enemy province: every AI war
                    // stalled at its own border. The target is always allowed.
                    bool passable = next == target || province.Controller == nation ||
                                    !world.Nations[nation].IsAtWarWith(province.Controller);
                    if (!passable) continue;
                    previous[next] = current;
                    queue[tail++] = next;
                }
            }
            if (!found) return -1;
            int node = target;
            while (previous[node] != from && previous[node] >= 0) node = previous[node];
            return node;
        }
    }
}
