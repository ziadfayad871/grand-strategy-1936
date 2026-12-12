using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Politics
{
    public enum Faction : byte
    {
        Army = 0,
        Clergy = 1,
        Landowners = 2,
        Workers = 3
    }

    /// <summary>
    /// Four factions stand behind every government: the officers, the clergy, the men who own the land, and the
    /// people who work it. Each one carries a mood (how it feels about the government today) and an influence (how
    /// much it could do about it). Every decision moves both, a faction that is angry and strong enough turns, and
    /// the moods together decide whether the country holds or drifts into unrest. All four numbers are stored in the
    /// save, so a campaign reads the same after a reload.
    /// </summary>
    public static class FactionSystem
    {
        public const int Count = 4;
        public const int RevoltMood = 20;      // below this the faction is ready to act
        public const int RevoltInfluence = 55; // and below this it cannot
        public const int MoodDriftPerMonth = 1; // every month each mood eases back toward the middle

        public static string NameArabic(Faction faction)
        {
            if (faction == Faction.Army) return "الجيش";
            if (faction == Faction.Clergy) return "رجال الدين";
            if (faction == Faction.Landowners) return "كبار الملاك";
            return "العمال";
        }

        public static string NameEnglish(Faction faction)
        {
            if (faction == Faction.Army) return "Army";
            if (faction == Faction.Clergy) return "Clergy";
            if (faction == Faction.Landowners) return "Landowners";
            return "Workers";
        }

        /// <summary>
        /// What each faction is worth in the country today, from the country's own numbers: the men under arms
        /// against the manpower pool, the share of the population that follows the state's faith, the wealth per
        /// head, and the size of the working population. Influence is recomputed, never invented.
        /// </summary>
        public static void Recompute(Simulation simulation, NationState nation)
        {
            if (nation == null) return;
            WorldState world = simulation.World;
            int provinces = 0, population = 0, wealth = 0, faithful = 0, men = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != nation.Id) continue;
                provinces++;
                population += province.Population;
                wealth += province.Wealth;
                int slot = nation.StateReligion;
                if (slot >= 0 && slot < province.Religion.Length) faithful += province.Population * province.Religion[slot] / 100;
            }
            for (int a = 0; a < nation.ArmyIds.Count; a++)
            {
                Army army = world.ArmyById(nation.ArmyIds[a]);
                if (army != null) men += army.Strength;
            }
            if (provinces == 0) return;

            int pool = Math.Max(1, nation.Manpower + men);
            nation.FactionInfluence[(int)Faction.Army] = (byte)Clamp(10 + 80L * men / pool, 5, 95);
            nation.FactionInfluence[(int)Faction.Clergy] = (byte)Clamp(population > 0 ? 10 + 80L * faithful / population : 30, 5, 95);
            nation.FactionInfluence[(int)Faction.Landowners] = (byte)Clamp(10 + 80L * wealth / Math.Max(1, population / 20), 5, 95);
            nation.FactionInfluence[(int)Faction.Workers] = (byte)Clamp(10 + 80L * population / Math.Max(1, population + wealth * 4), 5, 95);
        }

        /// <summary>Move a faction's mood, and say nothing when the mood is already at the rail.</summary>
        public static void Shift(NationState nation, Faction faction, int delta)
        {
            if (nation == null || delta == 0) return;
            int next = nation.FactionMood[(int)faction] + delta;
            nation.FactionMood[(int)faction] = (byte)Clamp(next, 0, 100);
        }

        /// <summary>One month of politics: moods ease back toward the middle, then the angry and the strong turn.</summary>
        public static void Tick(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation == null) continue;
                Recompute(simulation, nation);
                for (int f = 0; f < Count; f++)
                {
                    int mood = nation.FactionMood[f];
                    if (mood > 50) mood = Math.Max(50, mood - MoodDriftPerMonth);
                    else if (mood < 50) mood = Math.Min(50, mood + MoodDriftPerMonth);
                    nation.FactionMood[f] = (byte)mood;
                    if (mood >= RevoltMood || nation.FactionInfluence[f] < RevoltInfluence) continue;
                    // an angry faction with real weight behind it turns, and the country feels it
                    nation.Stability = (byte)Math.Max(0, nation.Stability - 6);
                    nation.FactionMood[f] = (byte)(mood + 12); // acting lets some of the anger out
                    int worst = -1;
                    for (int i = 0; i < world.Provinces.Length; i++)
                    {
                        if (world.Provinces[i].Controller != nation.Id) continue;
                        if (worst < 0 || world.Provinces[i].Unrest > world.Provinces[worst].Unrest) worst = i;
                    }
                    if (worst >= 0)
                        world.Provinces[worst].Unrest = (byte)Math.Min(100, world.Provinces[worst].Unrest + 12);
                    world.Events.Append(new SimEvent(world.Tick, EventType.FactionRevolt, nation.Id, 0, worst, -1, f, -1,
                        Visibility.Public));
                }
            }
        }

        /// <summary>What the moods add up to: a government its factions like holds together, a hated one drifts.</summary>
        public static int StabilityDrift(NationState nation)
        {
            if (nation == null) return 0;
            long weighted = 0, weight = 0;
            for (int f = 0; f < Count; f++)
            {
                weighted += (long)(nation.FactionMood[f] - 50) * nation.FactionInfluence[f];
                weight += nation.FactionInfluence[f];
            }
            if (weight == 0) return 0;
            return (int)Math.Round(weighted / (double)weight / 10.0);
        }

        /// <summary>The decisions the card names, applied where the decision is taken.</summary>
        public static void OnWarDeclared(NationState nation)
        {
            Shift(nation, Faction.Army, 12);
            Shift(nation, Faction.Workers, -8);
            Shift(nation, Faction.Clergy, 3);
        }

        public static void OnPeaceMade(NationState nation)
        {
            Shift(nation, Faction.Army, -10);
            Shift(nation, Faction.Workers, 8);
        }

        public static void OnTaxSet(NationState nation, int rate)
        {
            if (rate < nation.TaxRate && rate > 30)
            {
                Shift(nation, Faction.Workers, 3);
                Shift(nation, Faction.Landowners, 2);
            }
            else if (rate >= 50) { Shift(nation, Faction.Landowners, -6); Shift(nation, Faction.Workers, -10); }
            else if (rate <= 30) { Shift(nation, Faction.Landowners, 6); Shift(nation, Faction.Workers, 4); }
        }

        public static void OnUnrestSuppressed(NationState nation)
        {
            Shift(nation, Faction.Army, 6);
            Shift(nation, Faction.Workers, -12);
        }

        public static void OnCivicBuilt(NationState nation)
        {
            Shift(nation, Faction.Workers, 5);
            Shift(nation, Faction.Landowners, -2);
        }

        private static long Clamp(long value, long low, long high)
        {
            return value < low ? low : (value > high ? high : value);
        }
    }
}
