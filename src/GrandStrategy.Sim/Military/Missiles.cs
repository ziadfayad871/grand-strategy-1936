using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Military
{
    /// <summary>
    /// Missiles are the one weapon that skips the front line. A nation builds them with money, keeps them in an
    /// arsenal, and can only reach a province its own ground can already see within the missile's range. Air
    /// superiority over the target is the defence: a wing flying cover can shoot a missile down.
    /// </summary>
    public static class Missiles
    {
        public const byte ShortRange = 1;
        public const byte LongRange = 2;

        public const int ShortRangeCost = 80;
        public const int LongRangeCost = 200;
        public const int ShortRangeHops = 4;
        public const int LongRangeHops = 12;

        public const int UnrestAdded = 25;
        public const int ArmyDamage = 3;        // thousands of men
        public const int StabilityHit = 2;      // the attacker's own street does not like it
        public const int MaxInterceptPercent = 70;

        public static string NameOf(byte kind)
        {
            return kind == LongRange ? "Long-range missile" : "Short-range missile";
        }

        public static int CostOf(byte kind) { return kind == LongRange ? LongRangeCost : ShortRangeCost; }

        public static int RangeOf(byte kind) { return kind == LongRange ? LongRangeHops : ShortRangeHops; }

        public static bool IsValid(int kind) { return kind == ShortRange || kind == LongRange; }

        public static int Count(WorldState world, byte nation)
        {
            NationState state = world.Nation(nation);
            return state == null ? 0 : state.MissilesShort + state.MissilesLong;
        }

        /// <summary>Hops from the nearest province the nation controls to the target, or -1 when it cannot reach.</summary>
        public static int HopsFromOwnGround(GrandStrategy.Sim.Engine.Simulation simulation, byte nation, int target, int limit)
        {
            WorldState world = simulation.World;
            if (target < 0 || target >= world.Provinces.Length) return -1;
            int[] distance = new int[world.Provinces.Length];
            for (int i = 0; i < distance.Length; i++) distance[i] = -1;
            int[] queue = new int[world.Provinces.Length];
            int head = 0, tail = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                if (world.Provinces[i].Controller != nation) continue;
                distance[i] = 0;
                queue[tail++] = i;
            }
            while (head < tail)
            {
                int current = queue[head++];
                if (current == target) return distance[current];
                if (distance[current] >= limit) continue;
                int[] neighbours = simulation.Map.Neighbors(current);
                for (int n = 0; n < neighbours.Length; n++)
                {
                    int next = neighbours[n];
                    if (distance[next] != -1) continue;
                    distance[next] = distance[current] + 1;
                    queue[tail++] = next;
                }
            }
            return distance[target];
        }

        public static CommandResult Build(GrandStrategy.Sim.Engine.Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState nation = world.Nation(actor);
            if (nation == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            byte kind = (byte)Math.Max(0, Math.Min(255, command.Amount));
            if (!IsValid(kind)) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            int cost = CostOf(kind);
            if (nation.Treasury < cost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            nation.Treasury -= cost;
            if (kind == LongRange) nation.MissilesLong++; else nation.MissilesShort++;
            world.Events.Append(new SimEvent(world.Tick, EventType.MissileBuilt, actor, actor, -1, -1, kind, -1, Visibility.For(actor)));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        public static CommandResult Launch(GrandStrategy.Sim.Engine.Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState nation = world.Nation(actor);
            if (nation == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            int target = command.ProvinceId;
            if (target < 0 || target >= world.Provinces.Length) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = world.Provinces[target];
            if (province.Controller == actor) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (!nation.IsAtWarWith(province.Controller)) return new CommandResult(CommandOutcome.RejectedNotAtWar, command);

            byte kind = nation.MissilesLong > 0 ? LongRange : (nation.MissilesShort > 0 ? ShortRange : (byte)0);
            if (kind == 0) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            int hops = HopsFromOwnGround(simulation, actor, target, RangeOf(kind));
            if (hops < 0 || hops > RangeOf(kind)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            if (kind == LongRange) nation.MissilesLong--; else nation.MissilesShort--;

            int defence = AirDefencePercent(simulation, province.Controller, target);
            if (defence > 0 && simulation.Rng.NextInt(0, 100) < defence)
            {
                world.Events.Append(new SimEvent(world.Tick, EventType.MissileIntercepted, actor, province.Controller, target, -1, kind, -1, Visibility.Public));
                return new CommandResult(CommandOutcome.Accepted, command);
            }

            province.Unrest = (byte)Math.Min(100, province.Unrest + UnrestAdded);
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                if (army.ProvinceId != target || army.Nation != province.Controller) continue;
                army.Strength = Math.Max(0, army.Strength - ArmyDamage);
                army.Morale = (byte)Math.Max(0, army.Morale - 10);
            }
            nation.Stability = (byte)Math.Max(0, nation.Stability - StabilityHit);
            nation.ReputationLoss();
            world.Events.Append(new SimEvent(world.Tick, EventType.MissileStrike, actor, province.Controller, target, -1, kind, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>How likely the defender's own aircraft are to shoot this one down: superiority wings over the target.</summary>
        private static int AirDefencePercent(GrandStrategy.Sim.Engine.Simulation simulation, byte defender, int target)
        {
            WorldState world = simulation.World;
            int planes = 0;
            for (int i = 0; i < world.AirWings.Count; i++)
            {
                AirWing wing = world.AirWings[i];
                if (wing.Nation != defender || wing.Mission != AirMission.Superiority || wing.Planes <= 0) continue;
                int hops = HopsFromOwnGround(simulation, defender, target, AirSystem.ReachHops);
                if (hops < 0 || hops > AirSystem.ReachHops) continue;
                planes += wing.Planes;
            }
            if (planes <= 0) return 0;
            return Math.Min(MaxInterceptPercent, planes / 2);
        }
    }
}
