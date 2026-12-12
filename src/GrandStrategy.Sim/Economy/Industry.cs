using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>What a country's factories are and what they turn out in a month.</summary>
    public sealed class IndustryReport
    {
        public int CivilianFactories;
        public int MilitaryFactories;
        public int Goods;
        public int Weapons;
        public double SteelRatio;      // what coal and iron leave of the factories' output, 0..1
        public int WeaponsNeeded;      // what the armies ask for a month
        public int GoodsDemand;        // what the country's people want a month
        public int ConvertCost;
        public int ConvertMonths;
    }

    /// <summary>
    /// Industry and local armament. A civilian factory makes goods, a military one makes weapons, and both are held
    /// back by what the country digs up: no coal or iron and the line runs at a little over half. Converting a
    /// civilian factory into an arms plant is the player's lever, and it costs money and months of lost output.
    /// </summary>
    public static class Industry
    {
        public const int ConvertCost = 120;
        public const int ConvertMonths = 6;

        public static IndustryReport Of(Simulation simulation, NationState nation)
        {
            IndustryReport report = new IndustryReport();
            if (simulation == null || nation == null) return report;
            WorldState world = simulation.World;
            ResourceLine[] lines = Resources.Compute(world, nation);
            report.SteelRatio = Math.Min(Resources.RatioOf(lines, ResourceKind.Coal), Resources.RatioOf(lines, ResourceKind.Iron));
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation.Id) continue;
                if (province.Building == (byte)BuildingKind.CivilianFactory && province.BuildProgress >= 100) report.CivilianFactories++;
                if (province.Building == (byte)BuildingKind.MilitaryIndustry && province.BuildProgress >= 100) report.MilitaryFactories++;
                report.Goods += province.Goods;
                report.Weapons += province.Weapons;
            }
            for (int a = 0; a < world.Armies.Count; a++)
                if (world.Armies[a].Nation == nation.Id) report.WeaponsNeeded += Math.Max(1, world.Armies[a].Strength / 40);
            // the target the factories are measured against: what the people in the provinces the nation holds want
            long people = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == nation.Id) people += world.Provinces[p].Population;
            int perUnit = simulation.Config.PeoplePerGoodsUnit > 0 ? simulation.Config.PeoplePerGoodsUnit : 600;
            report.GoodsDemand = (int)Math.Max(1, people / perUnit);
            report.ConvertCost = ConvertCost;
            report.ConvertMonths = ConvertMonths;
            return report;
        }

        /// <summary>Turns a finished civilian factory into an arms plant: the line is rebuilt, so the months are real.</summary>
        public static CommandResult Convert(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            if (command.ProvinceId < 0 || command.ProvinceId >= world.Provinces.Length)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            ProvinceState province = world.Provinces[command.ProvinceId];
            if (province.Controller != actor.Id) return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (province.Building != (byte)BuildingKind.CivilianFactory || province.BuildProgress < 100)
                return new CommandResult(CommandOutcome.RejectedInvalidTarget, command);
            if (actor.Treasury < ConvertCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);

            actor.Treasury -= ConvertCost;
            province.Building = (byte)BuildingKind.MilitaryIndustry;
            province.BuildProgress = 0;
            return new CommandResult(CommandOutcome.Accepted, command);
        }
    }
}
