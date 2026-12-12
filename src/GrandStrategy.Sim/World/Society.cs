using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Engine;

namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// Schools and hospitals. Literacy and health are province numbers that the government pays for: a nation that
    /// funds them sees them climb and its people grow and research faster; a nation that does not sees them slip.
    /// The starting values are the country's own 1936 figures, copied to its provinces, so nothing is invented here.
    /// </summary>
    public static class Society
    {
        public const int MaxLiteracy = 95;
        public const int MinSpend = 0;
        public const int MaxSpend = 30;            // percent of the budget a nation may put into either
        public const int DefaultSpend = 10;
        public const int CostPerProvince = 2;      // treasury a month per province at 10% spending
        public const int SpendToGrow = 15;         // above this the schools and hospitals gain
        public const int SpendToShrink = 5;        // below this they lose ground

        /// <summary>tag: literacy percent, life-quality index, 1936 country figures.</summary>
        private static readonly Dictionary<string, int[]> Baseline = Build();

        /// <summary>
        /// Copies the country's figures onto its provinces at world creation. A province is not the country average:
        /// a rich province reads more and lives better than a poor one, so the country figure is scaled by how rich
        /// the province is against the average of its own country. The rule is stated here so the number on the
        /// province screen can be explained, and no figure is invented per province.
        /// </summary>
        public static void Seed(WorldState world)
        {
            double[] wealthSum = new double[world.Nations.Length];
            int[] provinceCount = new int[world.Nations.Length];
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Owner >= world.Nations.Length) continue;
                wealthSum[province.Owner] += province.Wealth;
                provinceCount[province.Owner]++;
            }
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                int[] figures;
                if (!Baseline.TryGetValue(TagOf(world, province.Owner), out figures)) { province.Literacy = 30; province.Health = 40; continue; }
                double average = provinceCount[province.Owner] == 0 ? 0 : wealthSum[province.Owner] / provinceCount[province.Owner];
                double factor = average <= 0 ? 1.0 : province.Wealth / average;
                if (factor < 0.4) factor = 0.4;
                if (factor > 1.6) factor = 1.6;
                province.Literacy = (byte)Math.Max(1, Math.Min(MaxLiteracy, Math.Round(figures[0] * (0.55 + 0.45 * factor))));
                province.Health = (byte)Math.Max(1, Math.Min(MaxLiteracy, Math.Round(figures[1] * (0.70 + 0.30 * factor))));
            }
        }

        private static string TagOf(WorldState world, byte nation)
        {
            NationState state = world.Nation(nation);
            return state == null ? "" : state.Tag;
        }

        /// <summary>The average literacy of the provinces a nation holds, 0..100.</summary>
        public static int LiteracyOf(WorldState world, byte nation)
        {
            long sum = 0; int count = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation) continue;
                sum += province.Literacy; count++;
            }
            return count == 0 ? 0 : (int)(sum / count);
        }

        /// <summary>The average health of the provinces a nation holds, 0..100.</summary>
        public static int HealthOf(WorldState world, byte nation)
        {
            long sum = 0; int count = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation) continue;
                sum += province.Health; count++;
            }
            return count == 0 ? 0 : (int)(sum / count);
        }

        /// <summary>What a month of the current spending costs the treasury.</summary>
        public static int MonthlyCost(WorldState world, NationState nation)
        {
            if (nation == null) return 0;
            int provinces = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == nation.Id) provinces++;
            return (nation.EducationSpend + nation.HealthSpend) * provinces * CostPerProvince / 10;
        }

        /// <summary>Monthly: the bill is paid, and what it bought shows up in the provinces that month.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation == null || nation.IsDefeated) continue;
                int cost = MonthlyCost(world, nation);
                bool paid = true;
                if (cost > 0)
                {
                    if (nation.Treasury >= cost) nation.Treasury -= cost;
                    else paid = false;   // an unpaid bill buys nothing
                }
                int literacyStep = paid ? Step(nation.EducationSpend) : -1;
                int healthStep = paid ? Step(nation.HealthSpend) : -1;
                for (int p = 0; p < world.Provinces.Length; p++)
                {
                    ProvinceState province = world.Provinces[p];
                    if (province.Controller != nation.Id) continue;
                    province.Literacy = (byte)Math.Max(0, Math.Min(MaxLiteracy, province.Literacy + literacyStep));
                    province.Health = (byte)Math.Max(0, Math.Min(MaxLiteracy, province.Health + healthStep));
                }
            }
        }

        /// <summary>The player's lever: how much of the budget goes to schools, and how much to hospitals.</summary>
        public static GrandStrategy.Sim.Commands.CommandResult SetSpend(Simulation simulation, GrandStrategy.Sim.Commands.SimCommand command, NationState actor)
        {
            if (actor == null) return new GrandStrategy.Sim.Commands.CommandResult(GrandStrategy.Sim.Commands.CommandOutcome.RejectedInvalidActor, command);
            if (command.Amount != 1 && command.Amount != 2)
                return new GrandStrategy.Sim.Commands.CommandResult(GrandStrategy.Sim.Commands.CommandOutcome.RejectedInvalidTarget, command);
            if (command.TextId < MinSpend || command.TextId > MaxSpend)
                return new GrandStrategy.Sim.Commands.CommandResult(GrandStrategy.Sim.Commands.CommandOutcome.RejectedInvalidTarget, command);
            if (command.Amount == 1) actor.EducationSpend = (byte)command.TextId;
            else actor.HealthSpend = (byte)command.TextId;
            return new GrandStrategy.Sim.Commands.CommandResult(GrandStrategy.Sim.Commands.CommandOutcome.Accepted, command);
        }

        private static int Step(int spend)
        {
            if (spend >= SpendToGrow) return 1;
            if (spend <= SpendToShrink) return -1;
            return 0;
        }

        private static Dictionary<string, int[]> Build()
        {
            Dictionary<string, int[]> t = new Dictionary<string, int[]>(StringComparer.Ordinal);
            Add(t, "USA", 96, 70); Add(t, "CAN", 95, 70); Add(t, "GBR", 99, 72); Add(t, "FRA", 92, 66);
            Add(t, "DEU", 97, 68); Add(t, "ITA", 78, 60); Add(t, "SUN", 75, 50); Add(t, "JAP", 94, 62);
            Add(t, "CHI", 25, 30); Add(t, "RAJ", 13, 26); Add(t, "EGY", 18, 32); Add(t, "TUR", 20, 34);
            Add(t, "IRN", 12, 28); Add(t, "IRQ", 15, 30); Add(t, "SAU", 5, 25); Add(t, "POL", 78, 58);
            Add(t, "CZS", 95, 64); Add(t, "AUT", 95, 64); Add(t, "HUN", 88, 58); Add(t, "ROM", 62, 48);
            Add(t, "BGR", 60, 48); Add(t, "YUG", 55, 46); Add(t, "GRC", 65, 50); Add(t, "ESP", 70, 52);
            Add(t, "POR", 45, 46); Add(t, "NLD", 97, 70); Add(t, "BEL", 95, 68); Add(t, "CHE", 97, 70);
            Add(t, "SWE", 99, 72); Add(t, "NOR", 99, 72); Add(t, "DNK", 99, 72); Add(t, "FIN", 98, 68);
            Add(t, "IRE", 95, 62); Add(t, "MEX", 35, 36); Add(t, "BRA", 30, 34); Add(t, "ARG", 65, 50);
            Add(t, "CHL", 60, 46); Add(t, "VEN", 30, 36); Add(t, "COL", 35, 36); Add(t, "PER", 25, 32);
            Add(t, "ZAF", 40, 40); Add(t, "AUS", 98, 72); Add(t, "NZL", 98, 72); Add(t, "SIA", 25, 32);
            Add(t, "ETH", 5, 22); Add(t, "LBR", 8, 24); Add(t, "AFG", 5, 22); Add(t, "MNG", 8, 24);
            return t;
        }

        private static void Add(Dictionary<string, int[]> table, string tag, int literacy, int health)
        {
            table[tag] = new int[] { literacy, health };
        }
    }
}
