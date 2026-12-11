using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Military
{
    /// <summary>What a fleet is doing. A fleet that is not patrolling does not hold the water.</summary>
    public static class FleetMission
    {
        public const byte Patrol = 1;
        public const byte Blockade = 2;
        public const byte Escort = 3;

        public static bool IsValid(int mission) { return mission >= Patrol && mission <= Escort; }

        public static string Name(byte mission)
        {
            if (mission == Blockade) return "Blockade";
            if (mission == Escort) return "Escort";
            return "Patrol";
        }
    }

    /// <summary>
    /// A fleet sits in a coastal province and holds the water around it. Ships are bought, not conjured: the
    /// hull count is what it fights with, and a fleet with no hulls is gone.
    /// </summary>
    public sealed class Fleet
    {
        public int Id;
        public byte Nation;
        public int ProvinceId;     // a coastal province: where the fleet is
        public int Ships;          // hulls
        public int Strength;       // men and gunnage, the number combat uses
        public byte Mission = FleetMission.Patrol;
        public int MoveTarget = -1;
        public byte MoveProgress;

        public bool IsMoving { get { return MoveTarget >= 0; } }
    }

    /// <summary>
    /// The sea is a place, not a modifier. A fleet in a province holds that water: an army can only cross a
    /// sea link where its nation holds the water, and a fleet on blockade cuts the enemy's income every month.
    /// Two hostile fleets in the same province fight, the way armies do, until one of them is gone.
    /// </summary>
    public static class NavySystem
    {
        public const int ShipCost = 8;              // treasury per hull
        public const int ShipsPerBuild = 5;
        public const int StrengthPerShip = 2;       // thousands of tons of fighting power
        public const int BlockadePercentPerFleet = 6;
        public const int MaxBlockadePercent = 30;
        public const int EscortReliefPercent = 4;

        public static Fleet Find(WorldState world, int fleetId)
        {
            for (int i = 0; i < world.Fleets.Count; i++)
                if (world.Fleets[i].Id == fleetId) return world.Fleets[i];
            return null;
        }

        public static List<Fleet> Of(WorldState world, byte nation)
        {
            List<Fleet> result = new List<Fleet>();
            for (int i = 0; i < world.Fleets.Count; i++)
                if (world.Fleets[i].Nation == nation) result.Add(world.Fleets[i]);
            return result;
        }

        /// <summary>True when this nation holds the water of that province: a fleet of its own there and no enemy fleet.</summary>
        public static bool SeaControl(Simulation simulation, int provinceId, byte nation)
        {
            WorldState world = simulation.World;
            bool mine = false;
            for (int i = 0; i < world.Fleets.Count; i++)
            {
                Fleet fleet = world.Fleets[i];
                if (fleet.ProvinceId != provinceId || fleet.Ships <= 0) continue;
                NationState other = world.Nation(fleet.Nation);
                if (fleet.Nation == nation) { mine = true; continue; }
                if (other != null && world.Nation(nation) != null && world.Nation(nation).IsAtWarWith(fleet.Nation)) return false;
            }
            return mine;
        }

        public static CommandResult Build(Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState nation = world.Nation(actor);
            if (nation == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            int provinceId = command.ProvinceId;
            if (provinceId < 0 || provinceId >= world.Provinces.Length) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!simulation.Map.Provinces[provinceId].IsCoastal) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (world.Provinces[provinceId].Controller != actor) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            int cost = ShipCost * ShipsPerBuild;
            if (nation.Treasury < cost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            nation.Treasury -= cost;
            Fleet fleet = new Fleet
            {
                Id = world.NextFleetId++,
                Nation = actor,
                ProvinceId = provinceId,
                Ships = ShipsPerBuild,
                Strength = ShipsPerBuild * StrengthPerShip
            };
            world.Fleets.Add(fleet);
            world.Events.Append(new SimEvent(world.Tick, EventType.FleetBuilt, actor, 0, provinceId, -1, fleet.Id, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command, fleet.Id);
        }

        public static CommandResult Move(Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            Fleet fleet = Find(world, command.ArmyId);
            if (fleet == null || fleet.Nation != actor) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            int target = command.ProvinceId;
            if (target < 0 || target >= world.Provinces.Length) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!simulation.Map.Provinces[target].IsCoastal) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            bool linked = false;
            int links = simulation.Sea.Count(fleet.ProvinceId);
            for (int i = 0; i < links; i++) if (simulation.Sea.At(fleet.ProvinceId, i) == target) { linked = true; break; }
            if (!linked) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            fleet.MoveTarget = target;
            fleet.MoveProgress = 0;
            return new CommandResult(CommandOutcome.Accepted, command, fleet.Id);
        }

        public static CommandResult SetMission(Simulation simulation, SimCommand command, byte actor)
        {
            Fleet fleet = Find(simulation.World, command.ArmyId);
            if (fleet == null || fleet.Nation != actor) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            if (!FleetMission.IsValid(command.Amount)) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            fleet.Mission = (byte)command.Amount;
            return new CommandResult(CommandOutcome.Accepted, command, fleet.Id);
        }

        public static CommandResult Disband(Simulation simulation, SimCommand command, byte actor)
        {
            Fleet fleet = Find(simulation.World, command.ArmyId);
            if (fleet == null || fleet.Nation != actor) return new CommandResult(CommandOutcome.RejectedNoSuchArmy, command);
            simulation.World.Fleets.Remove(fleet);
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Move the fleets along their sea links and let hostile fleets in one province fight.</summary>
        public static void Tick(Simulation simulation)
        {
            WorldState world = simulation.World;
            if (world.Fleets.Count == 0) return;
            int step = Math.Max(5, 100 / Math.Max(1, simulation.Config.BaseMoveTicksPerProvince));
            for (int i = 0; i < world.Fleets.Count; i++)
            {
                Fleet fleet = world.Fleets[i];
                if (!fleet.IsMoving) continue;
                fleet.MoveProgress = (byte)Math.Min(100, fleet.MoveProgress + step);
                if (fleet.MoveProgress >= 100)
                {
                    fleet.ProvinceId = fleet.MoveTarget;
                    fleet.MoveTarget = -1;
                    fleet.MoveProgress = 0;
                }
            }

            for (int i = 0; i < world.Fleets.Count; i++)
            {
                Fleet attacker = world.Fleets[i];
                if (attacker.Ships <= 0) continue;
                for (int j = 0; j < world.Fleets.Count; j++)
                {
                    if (i == j) continue;
                    Fleet defender = world.Fleets[j];
                    if (defender.Ships <= 0) continue;
                    if (defender.ProvinceId != attacker.ProvinceId) continue;
                    NationState a = world.Nation(attacker.Nation), b = world.Nation(defender.Nation);
                    if (a == null || b == null || !a.IsAtWarWith(b.Id)) continue;
                    // a completed naval doctrine is worth something in the fight itself, not only on a screen
                    double attackerPower = attacker.Strength * (attacker.Mission == FleetMission.Patrol ? 1.0 : 0.6) *
                        GrandStrategy.Sim.Science.ResearchSystem.NavyMultiplier(world, attacker.Nation);
                    double defenderPower = defender.Strength * (defender.Mission == FleetMission.Patrol ? 1.0 : 0.6) *
                        GrandStrategy.Sim.Science.ResearchSystem.NavyMultiplier(world, defender.Nation);
                    double total = attackerPower + defenderPower;
                    if (total <= 0) continue;
                    int attackerLoss = (int)Math.Max(1, Math.Round(attacker.Ships * (defenderPower / total) * 0.25));
                    int defenderLoss = (int)Math.Max(1, Math.Round(defender.Ships * (attackerPower / total) * 0.25));
                    attacker.Ships = Math.Max(0, attacker.Ships - attackerLoss);
                    defender.Ships = Math.Max(0, defender.Ships - defenderLoss);
                    attacker.Strength = attacker.Ships * StrengthPerShip;
                    defender.Strength = defender.Ships * StrengthPerShip;
                    world.Events.Append(new SimEvent(world.Tick, EventType.NavalBattle, attacker.Nation, defender.Nation,
                        attacker.ProvinceId, -1, attackerLoss + defenderLoss, -1, Visibility.Public));
                    if (defender.Ships <= 0) world.Fleets.Remove(defender);
                    if (attacker.Ships <= 0) { world.Fleets.Remove(attacker); break; }
                }
            }
        }

        /// <summary>The income multiplier a blockade puts on a nation: enemy fleets on blockade at its coast, less its escorts.</summary>
        public static double BlockadeMultiplier(WorldState world, byte nation)
        {
            NationState target = world.Nation(nation);
            if (target == null) return 1.0;
            int blockaders = 0, escorts = 0;
            for (int i = 0; i < world.Fleets.Count; i++)
            {
                Fleet fleet = world.Fleets[i];
                if (fleet.Ships <= 0) continue;
                if (fleet.Nation == nation)
                {
                    if (fleet.Mission == FleetMission.Escort) escorts++;
                    continue;
                }
                if (fleet.Mission != FleetMission.Blockade) continue;
                if (!target.IsAtWarWith(fleet.Nation)) continue;
                if (world.Provinces[fleet.ProvinceId].Controller != nation) continue;
                blockaders++;
            }
            if (blockaders == 0) return 1.0;
            int percent = blockaders * BlockadePercentPerFleet - escorts * EscortReliefPercent;
            if (percent < 0) percent = 0;
            if (percent > MaxBlockadePercent) percent = MaxBlockadePercent;
            return 1.0 - percent / 100.0;
        }

        /// <summary>Every coastal province a fleet in this province could sail to in one hop.</summary>
        public static List<int> Reachable(Simulation simulation, int provinceId)
        {
            List<int> result = new List<int>();
            int links = simulation.Sea.Count(provinceId);
            for (int i = 0; i < links; i++) result.Add(simulation.Sea.At(provinceId, i));
            return result;
        }
    }
}
