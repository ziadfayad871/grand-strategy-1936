
using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Politics
{
    /// <summary>One thing the street is talking about, and how loud it is.</summary>
    public sealed class PressItem
    {
        public byte Nation;
        public byte Kind;
        public int Heat;          // 0..100, read off the state that raised it
        public long SinceTick;
    }

    /// <summary>
    /// The press is not a news feed: a story trends only when the state produces it. High taxes make prices the
    /// story, a long war makes the war the story, unrest makes the street the story, and a poor name abroad makes
    /// corruption the story. Every trending story costs a point of stability a month; the government answers it
    /// by paying to address it, or by muzzling the papers and wearing the cost to its name.
    /// </summary>
    public static class PressSystem
    {
        public const byte Prices = 0;
        public const byte War = 1;
        public const byte Unrest = 2;
        public const byte Corruption = 3;
        public const int KindCount = 4;

        public const int AddressCost = 60;
        public const int AddressStability = 3;
        public const int MuzzleCost = 30;
        public const int MuzzleStability = 2;
        public const int MonthlyStabilityLoss = 1;

        public static readonly string[] NamesArabic = { "غلاء الأسعار", "الحرب", "الاضطراب", "الفساد" };

        public static string NameArabicOf(int kind)
        {
            return kind >= 0 && kind < NamesArabic.Length ? NamesArabic[kind] : "-";
        }

        public static List<PressItem> For(WorldState world, byte nation)
        {
            List<PressItem> list = new List<PressItem>();
            for (int i = 0; i < world.Press.Count; i++)
                if (world.Press[i].Nation == nation) list.Add(world.Press[i]);
            return list;
        }

        /// <summary>How loud each story is, as the state itself produces it this month.</summary>
        public static void Recompute(WorldState world, NationState nation)
        {
            int unrest = 0, held = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != nation.Id) continue;
                unrest += province.Unrest;
                held++;
            }
            int averageUnrest = held > 0 ? unrest / held : 0;

            int pricesHeat = nation.TaxRate > 50 ? (nation.TaxRate - 50) * 2 : 0;
            int warHeat = nation.WarExhaustion;
            int unrestHeat = averageUnrest > 40 ? (averageUnrest - 40) * 2 : 0;
            double reputation = nation.ReputationScore();
            int corruptionHeat = reputation < 0.5 ? (int)Math.Round((0.5 - reputation) * 200) : 0;

            Set(world, nation.Id, Prices, Math.Min(100, pricesHeat));
            Set(world, nation.Id, War, Math.Min(100, warHeat));
            Set(world, nation.Id, Unrest, Math.Min(100, unrestHeat));
            Set(world, nation.Id, Corruption, Math.Min(100, corruptionHeat));
        }

        private static void Set(WorldState world, byte nation, byte kind, int heat)
        {
            PressItem found = null;
            for (int i = 0; i < world.Press.Count; i++)
            {
                if (world.Press[i].Nation != nation || world.Press[i].Kind != kind) continue;
                found = world.Press[i];
                break;
            }
            if (heat <= 0)
            {
                if (found != null) world.Press.Remove(found);
                return;
            }
            if (found == null)
            {
                found = new PressItem { Nation = nation, Kind = kind, SinceTick = world.Tick };
                world.Press.Add(found);
            }
            found.Heat = heat;
        }

        /// <summary>Monthly: every trending story costs a point of stability, and a country with no story gains one.</summary>
        public static void Monthly(WorldState world)
        {
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation.IsDefeated) continue;
                Recompute(world, nation);
                int stories = 0;
                for (int i = 0; i < world.Press.Count; i++) if (world.Press[i].Nation == nation.Id) stories++;
                if (stories == 0)
                {
                    nation.Stability = (byte)Math.Min(100, nation.Stability + 1);
                    continue;
                }
                nation.Stability = (byte)Math.Max(0, nation.Stability - stories * MonthlyStabilityLoss);
            }
        }

        /// <summary>Answering the papers: a real address costs money, steadies the country, and the stories stop.</summary>
        public static CommandResult Address(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            if (actor == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            if (For(world, actor.Id).Count == 0) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < AddressCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= AddressCost;
            actor.Stability = (byte)Math.Min(100, actor.Stability + AddressStability);
            Clear(world, actor.Id);
            world.Events.Append(new SimEvent(world.Tick, EventType.SituationRaised, actor.Id, 0, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        /// <summary>Muzzling the papers: cheap and quiet, and it is written into the country's name abroad.</summary>
        public static CommandResult Muzzle(Simulation simulation, SimCommand command, NationState actor)
        {
            WorldState world = simulation.World;
            if (actor == null) return new CommandResult(CommandOutcome.RejectedInvalidActor, command);
            if (For(world, actor.Id).Count == 0) return new CommandResult(CommandOutcome.RejectedNotAllowed, command);
            if (actor.Treasury < MuzzleCost) return new CommandResult(CommandOutcome.RejectedInsufficientFunds, command);
            actor.Treasury -= MuzzleCost;
            actor.Stability = (byte)Math.Max(0, actor.Stability - MuzzleStability);
            actor.PressMuzzles++;
            Clear(world, actor.Id);
            world.Events.Append(new SimEvent(world.Tick, EventType.SpyExposed, actor.Id, 0, -1, -1, 0, -1, Visibility.Public));
            return new CommandResult(CommandOutcome.Accepted, command);
        }

        private static void Clear(WorldState world, byte nation)
        {
            for (int i = world.Press.Count - 1; i >= 0; i--)
                if (world.Press[i].Nation == nation) world.Press.RemoveAt(i);
        }
    }
}
