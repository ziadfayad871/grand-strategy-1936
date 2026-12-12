using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>
    /// Ports and customs. A port collects a tariff on what moves through it: the money is real income, and the
    /// tariff is the player's lever. A tariff above the smuggling threshold costs order in the port provinces,
    /// because what the tax makes expensive the smugglers make cheap.
    /// </summary>
    public static class Customs
    {
        public const int DefaultTariff = 15;
        public const int MaxTariff = 40;
        public const int SmugglingThreshold = 25;
        public const double RevenuePerWealth = 0.02;   // at a 10% tariff, a wealth-80 port pays 1.6 a month

        /// <summary>The ports a nation actually holds: a coastal province with a port built on it.</summary>
        public static int Ports(WorldState world, byte nation, ProvinceMap map)
        {
            int ports = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != nation) continue;
                if (province.Building != (byte)BuildingKind.Port) continue;
                if (map != null && i < map.Provinces.Length && !map.Provinces[i].IsCoastal) continue;
                ports++;
            }
            return ports;
        }

        /// <summary>What the customs houses bring in every month at the tariff the government has set.</summary>
        public static double Revenue(WorldState world, NationState nation, ProvinceMap map)
        {
            if (nation == null || map == null) return 0;
            double revenue = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != nation.Id) continue;
                if (province.Building != (byte)BuildingKind.Port) continue;
                if (i < map.Provinces.Length && !map.Provinces[i].IsCoastal) continue;
                revenue += province.Wealth * RevenuePerWealth * (nation.TariffRate / 10.0);
            }
            return revenue;
        }

        /// <summary>Monthly: a tariff past the threshold feeds the smugglers, and the port provinces notice.</summary>
        public static void Monthly(WorldState world, ProvinceMap map)
        {
            if (map == null) return;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation.IsDefeated || nation.TariffRate <= SmugglingThreshold) continue;
                int over = nation.TariffRate - SmugglingThreshold;
                for (int i = 0; i < world.Provinces.Length; i++)
                {
                    ProvinceState province = world.Provinces[i];
                    if (province.Controller != nation.Id) continue;
                    if (province.Building != (byte)BuildingKind.Port) continue;
                    if (i < map.Provinces.Length && !map.Provinces[i].IsCoastal) continue;
                    province.Unrest = (byte)Math.Min(100, province.Unrest + over / 5);
                }
            }
        }

        public static CommandResult SetTariff(Simulation simulation, SimCommand command, NationState actor)
        {
            if (actor == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            if (command.Amount < 0 || command.Amount > MaxTariff) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            actor.TariffRate = (byte)command.Amount;
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
