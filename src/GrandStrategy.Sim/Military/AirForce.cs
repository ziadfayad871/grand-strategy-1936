using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Military
{
    /// <summary>What an air wing is for. A wing only fights or interdicts while it is on that mission.</summary>
    public static class AirMission
    {
        public const byte Superiority = 1;
        public const byte Interdiction = 2;

        public static bool IsValid(int mission) { return mission >= Superiority && mission <= Interdiction; }

        public static string Name(byte mission)
        {
            return mission == Interdiction ? "Interdiction" : "Superiority";
        }
    }

    /// <summary>Wings of aircraft based at one of your air bases. Planes are bought; a wing with no planes is gone.</summary>
    public sealed class AirWing
    {
        public int Id;
        public byte Nation;
        public int ProvinceId;   // must be one of the nation's own provinces with an air base on it
        public int Planes;
        public byte Mission = AirMission.Superiority;
    }

    /// <summary>
    /// Air power is a reach, not a number in a table. A wing flies from an air base you hold: on superiority it
    /// fights enemy wings over the same province and lifts your armies inside three provinces; on interdiction
    /// it cuts the supply of the ground an enemy holds in that same reach. Two hostile wings over one province
    /// fight every tick, the way fleets do.
    /// </summary>
    public static class AirSystem
    {
        public const int PlanesPerBuild = 10;
        public const int PlaneCost = 5;              // treasury per plane
        public const int CombatPercent = 8;          // superiority lift for your armies in reach
        public const int InterdictionSupplyCut = 30; // supply points taken from enemy ground in reach
        public const int ReachHops = 3;
        public const int MaxPlanesPerWing = 200;

        public static AirWing Find(WorldState world, int wingId)
        {
            for (int i = 0; i < world.AirWings.Count; i++)
                if (world.AirWings[i].Id == wingId) return world.AirWings[i];
            return null;
        }

        public static List<AirWing> Of(WorldState world, byte nation)
        {
            List<AirWing> result = new List<AirWing>();
            for (int i = 0; i < world.AirWings.Count; i++)
                if (world.AirWings[i].Nation == nation) result.Add(world.AirWings[i]);
            return result;
        }

        /// <summary>True when the nation owns an air base in that province: aircraft need a runway.</summary>
        public static bool HasRunway(WorldState world, int provinceId, byte nation)
        {
            MilitaryBase basing = BaseSystem.At(world, provinceId);
            return basing != null && basing.Owner == nation && basing.Kind == BaseKind.Air;
        }

        public static CommandResult Build(Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState nation = world.Nation(actor);
            if (nation == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            int provinceId = command.ProvinceId;
            if (provinceId < 0 || provinceId >= world.Provinces.Length) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!HasRunway(world, provinceId, actor)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            int cost = PlanesPerBuild * PlaneCost;
            if (nation.Treasury < cost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            nation.Treasury -= cost;
            AirWing existing = null;
            for (int i = 0; i < world.AirWings.Count; i++)
                if (world.AirWings[i].ProvinceId == provinceId && world.AirWings[i].Nation == actor) existing = world.AirWings[i];
            if (existing != null)
            {
                existing.Planes = Math.Min(MaxPlanesPerWing, existing.Planes + PlanesPerBuild);
                return new CommandResult(CommandOutcome.Accepted, command, existing.Id);
            }
            AirWing wing = new AirWing { Id = world.NextWingId++, Nation = actor, ProvinceId = provinceId, Planes = PlanesPerBuild };
            world.AirWings.Add(wing);
            world.Events.Append(new SimEvent(world.Tick, EventType.WingFormed, actor, 0, provinceId, -1, wing.Id, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command, wing.Id);
        }

        public static CommandResult SetMission(Simulation simulation, SimCommand command, byte actor)
        {
            AirWing wing = Find(simulation.World, command.ArmyId);
            if (wing == null || wing.Nation != actor) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            if (!AirMission.IsValid(command.Amount)) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            wing.Mission = (byte)command.Amount;
            return new CommandResult(CommandOutcome.Accepted, command, wing.Id);
        }

        public static CommandResult Disband(Simulation simulation, SimCommand command, byte actor)
        {
            AirWing wing = Find(simulation.World, command.ArmyId);
            if (wing == null || wing.Nation != actor) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            simulation.World.AirWings.Remove(wing);
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Hostile wings over one province fight each tick; the weaker one loses aircraft.</summary>
        public static void Tick(Simulation simulation)
        {
            WorldState world = simulation.World;
            if (world.AirWings.Count == 0) return;
            for (int i = 0; i < world.AirWings.Count; i++)
            {
                AirWing attacker = world.AirWings[i];
                if (attacker.Planes <= 0) continue;
                for (int j = 0; j < world.AirWings.Count; j++)
                {
                    if (i == j) continue;
                    AirWing defender = world.AirWings[j];
                    if (defender.Planes <= 0) continue;
                    if (defender.ProvinceId != attacker.ProvinceId) continue;
                    NationState a = world.Nation(attacker.Nation), b = world.Nation(defender.Nation);
                    if (a == null || b == null || !a.IsAtWarWith(b.Id)) continue;
                    double aPower = attacker.Planes * (attacker.Mission == AirMission.Superiority ? 1.0 : 0.5) *
                                    GrandStrategy.Sim.Science.ResearchSystem.AirMultiplier(world, attacker.Nation);
                    double bPower = defender.Planes * (defender.Mission == AirMission.Superiority ? 1.0 : 0.5) *
                                    GrandStrategy.Sim.Science.ResearchSystem.AirMultiplier(world, defender.Nation);
                    double total = aPower + bPower;
                    if (total <= 0) continue;
                    int aLoss = (int)Math.Max(1, Math.Round(attacker.Planes * (bPower / total) * 0.20));
                    int bLoss = (int)Math.Max(1, Math.Round(defender.Planes * (aPower / total) * 0.20));
                    attacker.Planes = Math.Max(0, attacker.Planes - aLoss);
                    defender.Planes = Math.Max(0, defender.Planes - bLoss);
                    world.Events.Append(new SimEvent(world.Tick, EventType.AirBattle, attacker.Nation, defender.Nation,
                        attacker.ProvinceId, -1, aLoss + bLoss, -1, Visibility.Public));
                    if (defender.Planes <= 0) world.AirWings.Remove(defender);
                    if (attacker.Planes <= 0) { world.AirWings.Remove(attacker); break; }
                }
            }
        }

        /// <summary>The lift a nation's wings give an army in that province: only inside the wing's reach.</summary>
        public static double CombatMultiplier(Simulation simulation, byte nation, int provinceId)
        {
            WorldState world = simulation.World;
            if (world.AirWings.Count == 0) return 1.0;
            for (int i = 0; i < world.AirWings.Count; i++)
            {
                AirWing wing = world.AirWings[i];
                if (wing.Nation != nation || wing.Planes <= 0) continue;
                if (wing.Mission != AirMission.Superiority) continue;
                if (BaseSystem.HopsBetween(simulation, wing.ProvinceId, provinceId, ReachHops) >= 0)
                    return 1.0 + CombatPercent / 100.0;
            }
            return 1.0;
        }

        /// <summary>How much supply enemy interdiction takes off a province, 0..InterdictionSupplyCut.</summary>
        public static int InterdictionCut(Simulation simulation, byte controller, int provinceId)
        {
            WorldState world = simulation.World;
            if (world.AirWings.Count == 0) return 0;
            NationState owner = world.Nation(controller);
            if (owner == null) return 0;
            int cut = 0;
            for (int i = 0; i < world.AirWings.Count; i++)
            {
                AirWing wing = world.AirWings[i];
                if (wing.Planes <= 0 || wing.Mission != AirMission.Interdiction) continue;
                if (!owner.IsAtWarWith(wing.Nation)) continue;
                if (BaseSystem.HopsBetween(simulation, wing.ProvinceId, provinceId, ReachHops) >= 0)
                {
                    cut += InterdictionSupplyCut;
                    if (cut >= InterdictionSupplyCut) return InterdictionSupplyCut;
                }
            }
            return cut;
        }
    }
}
