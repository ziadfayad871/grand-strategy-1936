using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;

namespace GrandStrategy.Sim.World
{
    /// <summary>The three things a base can be. The kind decides what it does for the owner, not how it looks.</summary>
    public static class BaseKind
    {
        public const byte Army = 1;
        public const byte Naval = 2;
        public const byte Air = 3;

        public static bool IsValid(int kind) { return kind >= Army && kind <= Air; }

        public static string Name(byte kind)
        {
            if (kind == Naval) return "Naval base";
            if (kind == Air) return "Air base";
            return "Army base";
        }
    }

    /// <summary>
    /// A base is a place one nation holds on ground another nation owns, and that split is the whole point:
    /// the owner supplies from it and flies from it, the host can throw it out and pays for that with anger.
    /// </summary>
    public sealed class MilitaryBase
    {
        public int Id;
        public int ProvinceId;
        public byte Owner;        // the nation that holds the base
        public byte Host;         // the nation whose province it stands on
        public byte Kind;         // BaseKind
        public string Name;       // the real name of the place, so the map reads like the world
        public long BuiltTick;
        public bool Granted;      // true when the host granted it rather than the owner building on its own ground

        public bool IsAbroad { get { return Owner != Host; } }
    }

    /// <summary>
    /// Bases are modelled, not decorated. Every base is a supply source for its owner, a naval base opens a sea
    /// lane to the owner's own coast without the owner having to hold the coast in between, and an air base adds
    /// ten percent to the combat power of the owner's armies within four hops of it.
    ///
    /// Permission is deterministic: a host grants basing when the two are allied, or when the asker is at least
    /// twice the host's size and the two are not at war. Nothing here rolls dice.
    /// </summary>
    public static class BaseSystem
    {
        public const int BuildCost = 60;
        public const int RequestCost = 40;
        public const int ExpelAnger = 25;
        public const int AirSupportHops = 4;
        public const int AirSupportPercent = 10;
        public const int NavalReachLinks = 8;
        public const int NavalSeedDistance = 2;

        public static MilitaryBase Find(WorldState world, int baseId)
        {
            for (int i = 0; i < world.Bases.Count; i++)
                if (world.Bases[i].Id == baseId) return world.Bases[i];
            return null;
        }

        /// <summary>The base standing in a province, or null. One base per province keeps the map readable.</summary>
        public static MilitaryBase At(WorldState world, int provinceId)
        {
            for (int i = 0; i < world.Bases.Count; i++)
                if (world.Bases[i].ProvinceId == provinceId) return world.Bases[i];
            return null;
        }

        public static bool Has(WorldState world, int provinceId, byte owner)
        {
            MilitaryBase b = At(world, provinceId);
            return b != null && b.Owner == owner;
        }

        public static int Count(WorldState world, byte owner, byte kind)
        {
            int n = 0;
            for (int i = 0; i < world.Bases.Count; i++)
                if (world.Bases[i].Owner == owner && world.Bases[i].Kind == kind) n++;
            return n;
        }

        public static List<MilitaryBase> Of(WorldState world, byte owner)
        {
            List<MilitaryBase> result = new List<MilitaryBase>();
            for (int i = 0; i < world.Bases.Count; i++)
                if (world.Bases[i].Owner == owner) result.Add(world.Bases[i]);
            return result;
        }

        /// <summary>True when this nation may build on that province: its own ground, or a subject's ground.</summary>
        public static bool CanBuildOn(WorldState world, byte nation, int provinceId)
        {
            if (provinceId < 0 || provinceId >= world.Provinces.Length) return false;
            ProvinceState province = world.Provinces[provinceId];
            if (province.Controller != nation) return false;
            if (province.Owner == nation) return true;
            NationState owner = world.Nation(province.Owner);
            return owner != null && owner.Overlord == nation;
        }

        public static CommandResult Build(Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState nation = world.Nation(actor);
            if (nation == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            if (!BaseKind.IsValid(command.Amount)) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!CanBuildOn(world, actor, command.ProvinceId)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (At(world, command.ProvinceId) != null) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (nation.Treasury < BuildCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            nation.Treasury -= BuildCost;
            MilitaryBase built = Add(world, command.ProvinceId, actor, world.Provinces[command.ProvinceId].Owner,
                (byte)command.Amount, null, world.Tick);
            world.Events.Append(new SimEvent(world.Tick, EventType.BaseBuilt, actor, built.Host, command.ProvinceId, -1,
                built.Id, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Ask a host for ground. The answer is decided here, in the open, and recorded as an event either way.</summary>
        public static CommandResult Request(Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState asker = world.Nation(actor);
            NationState host = world.Nation(command.TargetNation);
            if (asker == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            if (host == null || host.Id == actor) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!BaseKind.IsValid(command.Amount)) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (command.ProvinceId < 0 || command.ProvinceId >= world.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (world.Provinces[command.ProvinceId].Owner != host.Id)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (At(world, command.ProvinceId) != null) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (asker.Treasury < RequestCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            if (asker.IsAtWarWith(host.Id)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            asker.Treasury -= RequestCost;
            bool granted = AcceptsRequest(world, actor, host.Id);
            world.Events.Append(new SimEvent(world.Tick, EventType.BaseRequested, actor, host.Id, command.ProvinceId, -1,
                granted ? 1 : 0, -1, Visibility.Public));
            if (!granted) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            MilitaryBase grantedBase = Add(world, command.ProvinceId, actor, host.Id, (byte)command.Amount, null, world.Tick);
            grantedBase.Granted = true;
            world.Events.Append(new SimEvent(world.Tick, EventType.BaseBuilt, actor, host.Id, command.ProvinceId, -1,
                grantedBase.Id, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>The host's answer: allies get in, so does anyone twice the host's size who is not fighting it.</summary>
        public static bool AcceptsRequest(WorldState world, byte asker, byte host)
        {
            NationState askerState = world.Nation(asker);
            NationState hostState = world.Nation(host);
            if (askerState == null || hostState == null) return false;
            if (askerState.IsAtWarWith(host)) return false;
            if (askerState.IsAlliedWith(host)) return true;
            if (hostState.Overlord == asker) return true;
            if (hostState.Overlord != Subjects.NoOverlord) return false;   // a subject cannot lend ground it does not own
            return MilitaryPower(world, asker) >= 2 * MilitaryPower(world, host);
        }

        /// <summary>Province count plus the men under arms. The same yardstick the diplomacy screen shows.</summary>
        public static int MilitaryPower(WorldState world, byte nation)
        {
            int power = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Owner == nation) power += 2;
            for (int i = 0; i < world.Armies.Count; i++)
                if (world.Armies[i].Nation == nation) power += Math.Max(0, world.Armies[i].Strength) / 50;
            return power;
        }

        /// <summary>The owner shuts its own base; the host throws one out and pays for it in anger.</summary>
        public static CommandResult Close(Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            if (world.Nation(actor) == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            MilitaryBase target = command.ProvinceId >= 0 ? At(world, command.ProvinceId) : Find(world, command.Amount);
            if (target == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            bool ownerClosing = target.Owner == actor;
            bool hostExpelling = target.Host == actor;
            if (!ownerClosing && !hostExpelling) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);

            world.Bases.Remove(target);
            if (hostExpelling && target.Owner != actor)
            {
                NationState expeller = world.Nation(actor);
                NationState holder = world.Nation(target.Owner);
                if (expeller != null && holder != null)
                {
                    int anger = expeller.Grievances[holder.Id] + ExpelAnger;
                    expeller.Grievances[holder.Id] = (byte)(anger > 255 ? 255 : anger);
                    holder.ReputationLoss();
                }
            }

            world.Events.Append(new SimEvent(world.Tick, EventType.BaseClosed, actor, target.Owner, target.ProvinceId, -1,
                hostExpelling && !ownerClosing ? 1 : 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        private static MilitaryBase Add(WorldState world, int provinceId, byte owner, byte host, byte kind, string name, long tick)
        {
            MilitaryBase added = new MilitaryBase
            {
                Id = world.NextBaseId++,
                ProvinceId = provinceId,
                Owner = owner,
                Host = host,
                Kind = kind,
                Name = string.IsNullOrEmpty(name) ? DefaultName(world, provinceId, kind) : name,
                BuiltTick = tick
            };
            world.Bases.Add(added);
            return added;
        }

        private static string DefaultName(WorldState world, int provinceId, byte kind)
        {
            ProvinceState province = world.Provinces[provinceId];
            string place = province != null && !string.IsNullOrEmpty(province.NameArabic) ? province.NameArabic : "Province " + provinceId;
            return BaseKind.Name(kind) + ", " + place;
        }

        /// <summary>
        /// The combat bonus an air base gives: ten percent to the owner's armies within four hops of the base.
        /// Read every time from the world, so losing the base loses the bonus the same day.
        /// </summary>
        public static double AirSupportMultiplier(Simulation simulation, byte nation, int provinceId)
        {
            WorldState world = simulation.World;
            if (world.Bases.Count == 0) return 1.0;
            for (int i = 0; i < world.Bases.Count; i++)
            {
                MilitaryBase b = world.Bases[i];
                if (b.Kind != BaseKind.Air || b.Owner != nation) continue;
                if (HopsBetween(simulation, b.ProvinceId, provinceId, AirSupportHops) >= 0)
                    return 1.0 + AirSupportPercent / 100.0;
            }
            return 1.0;
        }

        /// <summary>Breadth-first hops over the land graph, or -1 when the target is further than the limit.</summary>
        public static int HopsBetween(Simulation simulation, int from, int to, int limit)
        {
            if (from == to) return 0;
            WorldState world = simulation.World;
            int count = world.Provinces.Length;
            int[] distance = new int[count];
            for (int i = 0; i < count; i++) distance[i] = -1;
            int[] queue = new int[count];
            int head = 0, tail = 0;
            queue[tail++] = from;
            distance[from] = 0;
            while (head < tail)
            {
                int current = queue[head++];
                int d = distance[current];
                if (d >= limit) continue;
                int[] neighbours = simulation.Map.Neighbors(current);
                for (int i = 0; i < neighbours.Length; i++)
                {
                    int next = neighbours[i];
                    if (distance[next] >= 0) continue;
                    distance[next] = d + 1;
                    if (next == to) return d + 1;
                    queue[tail++] = next;
                }
            }
            return distance[to];
        }

        /// <summary>The province ids a naval base opens a sea lane to: the owner's own coast within eight sea links.</summary>
        public static List<int> NavalReach(Simulation simulation, int baseProvince, byte owner)
        {
            List<int> reached = new List<int>();
            WorldState world = simulation.World;
            if (baseProvince < 0 || baseProvince >= world.Provinces.Length) return reached;
            int count = world.Provinces.Length;
            int[] distance = new int[count];
            for (int i = 0; i < count; i++) distance[i] = -1;
            int[] queue = new int[count];
            int head = 0, tail = 0;
            queue[tail++] = baseProvince;
            distance[baseProvince] = 0;
            while (head < tail)
            {
                int current = queue[head++];
                int d = distance[current];
                if (d >= NavalReachLinks) continue;
                int links = simulation.Sea.Count(current);
                for (int i = 0; i < links; i++)
                {
                    int next = simulation.Sea.At(current, i);
                    if (distance[next] >= 0) continue;
                    distance[next] = d + 1;
                    queue[tail++] = next;
                    if (world.Provinces[next].Controller == owner) reached.Add(next);
                }
            }
            return reached;
        }

        /// <summary>How far a naval base reaches along the sea lanes: every province inside the same link budget the
        /// supply pass walks (<see cref="NavalReachLinks"/>). This is the reach a player is shown; NavalReach above
        /// is the narrower list of lanes already under the owner's control, which is empty in peacetime.</summary>
        public static List<int> NavalRange(Simulation simulation, int baseProvince)
        {
            List<int> reached = new List<int>();
            WorldState world = simulation.World;
            if (baseProvince < 0 || baseProvince >= world.Provinces.Length) return reached;
            int count = world.Provinces.Length;
            int[] distance = new int[count];
            for (int i = 0; i < count; i++) distance[i] = -1;
            int[] queue = new int[count];
            int head = 0, tail = 0;
            queue[tail++] = baseProvince;
            distance[baseProvince] = 0;
            while (head < tail)
            {
                int current = queue[head++];
                int d = distance[current];
                if (d >= NavalReachLinks) continue;
                int links = simulation.Sea.Count(current);
                for (int i = 0; i < links; i++)
                {
                    int next = simulation.Sea.At(current, i);
                    if (distance[next] >= 0) continue;
                    distance[next] = d + 1;
                    queue[tail++] = next;
                    reached.Add(next);
                }
            }
            return reached;
        }

        /// <summary>
        /// The bases the world starts with, at their real places. A base is only placed when the nation that holds
        /// it exists in this era's map; the host is whoever owns the ground under the coordinates.
        /// </summary>
        public static List<MilitaryBase> Seed(ProvinceMap map, WorldState world)
        {
            bool era1936 = !string.IsNullOrEmpty(map.Era) && map.Era.IndexOf("1936", StringComparison.Ordinal) >= 0;
            string[][] table = era1936 ? Bases1936 : Bases2026;
            List<MilitaryBase> result = new List<MilitaryBase>();
            for (int i = 0; i < table.Length; i++)
            {
                string[] row = table[i];
                string name = row[0];
                double lon = ParseDouble(row[1]);
                double lat = ParseDouble(row[2]);
                byte kind = (byte)(row[3] == "naval" ? BaseKind.Naval : row[3] == "air" ? BaseKind.Air : BaseKind.Army);
                int owner = map.FindNationByTag(row[4]);
                if (owner <= 0) continue;
                int provinceId = map.FindProvinceAt(lon, lat, 2.0);
                if (provinceId < 0) continue;
                bool taken = false;
                for (int b = 0; b < result.Count; b++) if (result[b].ProvinceId == provinceId) { taken = true; break; }
                if (taken) continue;
                byte host = world.Provinces[provinceId].Owner;
                if (host == 0) continue;
                result.Add(new MilitaryBase
                {
                    Id = result.Count + 1,
                    ProvinceId = provinceId,
                    Owner = (byte)owner,
                    Host = host,
                    Kind = kind,
                    Name = name,
                    BuiltTick = 0,
                    Granted = host != owner
                });
            }
            return result;
        }

        private static double ParseDouble(string text)
        {
            double value;
            return double.TryParse(text, System.Globalization.NumberStyles.Float,
                System.Globalization.CultureInfo.InvariantCulture, out value) ? value : 0.0;
        }

        // name, lon, lat, kind, owner tag
        private static readonly string[][] Bases1936 =
        {
            new[] { "Suez Canal", "32.55", "29.97", "naval", "GBR" },
            new[] { "RAF Habbaniyah", "43.57", "33.37", "air", "GBR" },
            new[] { "Singapore Naval Base", "103.83", "1.30", "naval", "GBR" },
            new[] { "Bizerte", "9.87", "37.29", "naval", "FRA" },
            new[] { "Mers-el-Kebir", "-0.65", "35.73", "naval", "FRA" },
            new[] { "Beirut", "35.50", "33.89", "army", "FRA" },
            new[] { "Tripoli", "13.19", "32.90", "army", "ITA" },
            new[] { "Kwantung Leased Territory", "121.60", "38.80", "army", "JAP" },
            new[] { "Yokosuka", "139.67", "35.29", "naval", "JAP" },
            new[] { "Sevastopol", "33.52", "44.61", "naval", "SUN" },
            new[] { "Panama Canal Zone", "-79.60", "9.15", "army", "USA" },
            new[] { "Guantanamo Bay", "-75.15", "19.90", "naval", "USA" },
            new[] { "Pearl Harbor", "-157.95", "21.35", "naval", "USA" }
        };

        private static readonly string[][] Bases2026 =
        {
            new[] { "Ramstein", "7.60", "49.44", "air", "USA" },
            new[] { "Naval Station Rota", "-6.35", "36.62", "naval", "USA" },
            new[] { "Yokosuka", "139.67", "35.29", "naval", "USA" },
            new[] { "Camp Humphreys", "127.03", "36.96", "army", "USA" },
            new[] { "Guantanamo Bay", "-75.15", "19.90", "naval", "USA" },
            new[] { "Incirlik", "35.42", "37.00", "air", "USA" },
            new[] { "Camp Lemonnier", "43.15", "11.55", "army", "USA" },
            new[] { "Al Udeid", "51.32", "25.12", "air", "USA" },
            new[] { "Pearl Harbor", "-157.95", "21.35", "naval", "USA" },
            new[] { "Tartus", "35.87", "34.90", "naval", "RUS" },
            new[] { "Hmeimim", "35.95", "35.40", "air", "RUS" },
            new[] { "Kant", "74.85", "42.85", "air", "RUS" },
            new[] { "Gyumri", "43.85", "40.79", "army", "RUS" },
            new[] { "Sevastopol", "33.52", "44.61", "naval", "RUS" },
            new[] { "RAF Akrotiri", "32.99", "34.59", "air", "GBR" },
            new[] { "Gibraltar", "-5.35", "36.14", "naval", "GBR" },
            new[] { "Chinese Support Base, Djibouti", "43.13", "11.60", "naval", "CHN" },
            new[] { "French Base, Djibouti", "43.14", "11.58", "air", "FRA" },
            new[] { "Sigonella", "14.92", "37.40", "air", "ITA" }
        };
    }
}
