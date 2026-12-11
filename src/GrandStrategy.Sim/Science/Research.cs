using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Science
{
    /// <summary>One technology: what it is called, what it costs in research points, and what it unlocks.</summary>
    public sealed class TechDefinition
    {
        public byte Id;
        public string Name;
        public string Category;   // Army, Air, Science, Industry
        public int Cost;          // research points
        public byte Requires;     // 0 for none
        public string Effect;     // the line the player reads
        public string Short;      // the one-line name a card can show without truncating
    }

    /// <summary>
    /// The research table. These are the things a 1936-1945 war actually turned on, not a generic tech tree:
    /// small-unit weapons, artillery doctrine, armour, fighters, radar, the assembly line, synthetic fuel and
    /// logistics. Every entry names the effect it has, and the effect is read from the completed list, so a
    /// technology is worth exactly what it says and nothing else.
    /// </summary>
    public static class Techs
    {
        public const byte InfantryWeapons = 1;
        public const byte ArtilleryDoctrine = 2;
        public const byte Armour = 3;
        public const byte FighterAircraft = 4;
        public const byte Radar = 5;
        public const byte AssemblyLine = 6;
        public const byte SyntheticFuel = 7;
        public const byte Logistics = 8;

        public static readonly TechDefinition[] All =
        {
            new TechDefinition { Id = InfantryWeapons, Name = "Improved Infantry Weapons", Category = "Army", Cost = 60, Requires = 0, Effect = "+6% army power", Short = "Infantry" },
            new TechDefinition { Id = ArtilleryDoctrine, Name = "Artillery Doctrine", Category = "Army", Cost = 90, Requires = InfantryWeapons, Effect = "+8% army power", Short = "Artillery" },
            new TechDefinition { Id = Armour, Name = "Armour", Category = "Army", Cost = 130, Requires = ArtilleryDoctrine, Effect = "+10% army power", Short = "Armour" },
            new TechDefinition { Id = FighterAircraft, Name = "Fighter Aircraft", Category = "Air", Cost = 100, Requires = 0, Effect = "+4% army power, +10% in the air", Short = "Fighters" },
            new TechDefinition { Id = Radar, Name = "Radar", Category = "Science", Cost = 110, Requires = FighterAircraft, Effect = "+5% army power", Short = "Radar" },
            new TechDefinition { Id = AssemblyLine, Name = "Assembly Line", Category = "Industry", Cost = 100, Requires = 0, Effect = "+8% income", Short = "Assembly Line" },
            new TechDefinition { Id = SyntheticFuel, Name = "Synthetic Fuel", Category = "Industry", Cost = 140, Requires = AssemblyLine, Effect = "+6% income", Short = "Synthetic Fuel" },
            new TechDefinition { Id = Logistics, Name = "Logistics", Category = "Science", Cost = 120, Requires = 0, Effect = "+1 supply hop", Short = "Logistics" }
        };

        public static TechDefinition Get(int id)
        {
            for (int i = 0; i < All.Length; i++) if (All[i].Id == id) return All[i];
            return null;
        }

        public static int Count { get { return All.Length; } }
    }

    /// <summary>
    /// Research is a project, not a menu: a nation works on one technology at a time, points arrive every month
    /// from its industry and its ground, and a finished technology is written into the nation and read back
    /// wherever it matters. Machines pick their own next project, so the world does not stand still.
    /// </summary>
    public static class ResearchSystem
    {
        public const int BasePointsPerMonth = 4;
        public const int MaxPointsPerMonth = 40;

        /// <summary>Points a nation puts into its project every month: a base rate, factories, and size of the country.</summary>
        public static int PointsPerMonth(WorldState world, byte nation)
        {
            int factories = 0, provinces = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != nation) continue;
                provinces++;
                if (province.Building == (byte)GrandStrategy.Sim.Economy.BuildingKind.CivilianFactory) factories++;
            }
            int points = BasePointsPerMonth + factories + provinces / 20;
            return points > MaxPointsPerMonth ? MaxPointsPerMonth : points;
        }

        public static bool Has(NationState nation, int techId)
        {
            if (nation == null) return false;
            for (int i = 0; i < nation.Techs.Count; i++) if (nation.Techs[i] == techId) return true;
            return false;
        }

        public static bool CanStart(NationState nation, TechDefinition tech)
        {
            if (nation == null || tech == null) return false;
            if (Has(nation, tech.Id)) return false;
            if (tech.Requires != 0 && !Has(nation, tech.Requires)) return false;
            return true;
        }

        public static CommandResult Start(Simulation simulation, SimCommand command, byte actor)
        {
            WorldState world = simulation.World;
            NationState nation = world.Nation(actor);
            if (nation == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            TechDefinition tech = Techs.Get(command.Amount);
            if (tech == null) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (!CanStart(nation, tech)) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            nation.ResearchTech = tech.Id;
            nation.ResearchProgress = 0;
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Monthly tick: every nation with a project pushes it forward, and finished work lands.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation.IsDefeated) continue;
                TechDefinition current = Techs.Get(nation.ResearchTech);
                if (current == null || Has(nation, current.Id))
                {
                    nation.ResearchTech = 0;
                    nation.ResearchProgress = 0;
                    current = null;
                }
                if (current == null)
                {
                    // the machines keep their own laboratories busy; the player decides for itself
                    if (nation.Id == world.PlayerNation) continue;
                    TechDefinition next = CheapestAvailable(nation);
                    if (next == null) continue;
                    nation.ResearchTech = next.Id;
                    nation.ResearchProgress = 0;
                    current = next;
                }
                nation.ResearchProgress += PointsPerMonth(world, nation.Id);
                if (nation.ResearchProgress < current.Cost) continue;
                nation.Techs.Add(current.Id);
                nation.ResearchTech = 0;
                nation.ResearchProgress = 0;
                world.Events.Append(new SimEvent(world.Tick, EventType.TechCompleted, nation.Id, 0, -1, -1, current.Id, -1,
                    nation.Id == world.PlayerNation ? Visibility.Public : Visibility.For(nation.Id)));
            }
        }

        public static TechDefinition CheapestAvailable(NationState nation)
        {
            TechDefinition best = null;
            for (int i = 0; i < Techs.All.Length; i++)
            {
                TechDefinition tech = Techs.All[i];
                if (!CanStart(nation, tech)) continue;
                if (best == null || tech.Cost < best.Cost) best = tech;
            }
            return best;
        }

        /// <summary>The army multiplier from completed work: weapons, doctrine, armour, fighters, radar.</summary>
        public static double ArmyMultiplier(WorldState world, byte nation)
        {
            NationState state = world.Nation(nation);
            if (state == null || state.Techs.Count == 0) return 1.0;
            double bonus = 0;
            if (Has(state, Techs.InfantryWeapons)) bonus += 0.06;
            if (Has(state, Techs.ArtilleryDoctrine)) bonus += 0.08;
            if (Has(state, Techs.Armour)) bonus += 0.10;
            if (Has(state, Techs.FighterAircraft)) bonus += 0.04;
            if (Has(state, Techs.Radar)) bonus += 0.05;
            return 1.0 + bonus;
        }

        public static double AirMultiplier(WorldState world, byte nation)
        {
            NationState state = world.Nation(nation);
            if (state == null) return 1.0;
            return Has(state, Techs.FighterAircraft) ? 1.10 : 1.0;
        }

        public static double IncomeMultiplier(WorldState world, byte nation)
        {
            NationState state = world.Nation(nation);
            if (state == null || state.Techs.Count == 0) return 1.0;
            double bonus = 0;
            if (Has(state, Techs.AssemblyLine)) bonus += 0.08;
            if (Has(state, Techs.SyntheticFuel)) bonus += 0.06;
            return 1.0 + bonus;
        }

        public static int ExtraSupplyHops(WorldState world, byte nation)
        {
            NationState state = world.Nation(nation);
            return state != null && Has(state, Techs.Logistics) ? 1 : 0;
        }
    }
}
