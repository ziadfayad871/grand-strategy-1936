using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Sim.Economy
{
    public enum ResourceKind { Oil = 0, Coal = 1, Iron = 2, Rubber = 3 }

    /// <summary>One nation's month in one resource: what it digs up, what it needs, and the gap between them.</summary>
    public sealed class ResourceLine
    {
        public ResourceKind Kind;
        public double Output;   // thousand tonnes this month
        public double Need;     // thousand tonnes this month
        public double Balance { get { return Output - Need; } }
        public double Ratio { get { return Need <= 0.0001 ? 1.0 : Math.Min(1.0, Output / Need); } }
    }

    /// <summary>
    /// Natural resources. Every number in the table below is a real 1936 production figure for the country, in
    /// thousand tonnes a year; nothing here is invented per province. A province's share of its country's output is
    /// its share of that country's population, and a country that loses provinces loses the same share of its
    /// production, so the panel can honestly say "your share of the country's output".
    ///
    /// What a country does not dig up it must buy, and that shortage is felt in the simulation: coal and iron cap
    /// what the factories can make, oil caps what the army can move, a coal winter raises unrest, and a surplus is
    /// sold for money.
    /// </summary>
    public static class Resources
    {
        public const int KindCount = 4;
        public static readonly string[] NamesEn = { "Oil", "Coal", "Iron", "Rubber" };
        public static readonly string[] NamesAr = { "بترول", "فحم", "حديد", "مطاط" };

        /// <summary>Treasury a thousand tonnes of surplus brings in a month. Oil and rubber travel, coal does not.</summary>
        private static readonly double[] PricePerThousand = { 0.020, 0.0012, 0.006, 0.030 };

        public const double CoalUnrestBelow = 0.75;   // a coal shortage this deep is a cold winter
        public const double OilStrengthLoss = 0.06;   // share of an army's strength an oil drought costs a month

        /// <summary>tag: oil, coal, iron ore, rubber, thousand tonnes produced in 1936.</summary>
        private static readonly Dictionary<string, double[]> Table = Build();

        /// <summary>Modern ISO codes the 2026 map uses, pointed at the 1936 country that held the same land.</summary>
        private static readonly Dictionary<string, string> ModernAlias = BuildAlias();

        public static double AnnualOutput(string tag, int kind)
        {
            if (string.IsNullOrEmpty(tag) || kind < 0 || kind >= KindCount) return 0;
            double[] row;
            if (!Table.TryGetValue(tag, out row))
            {
                string alias;
                if (!ModernAlias.TryGetValue(tag, out alias) || !Table.TryGetValue(alias, out row)) return 0;
            }
            return row[kind];
        }

        /// <summary>Everything one nation has and needs this month, in one pass over its provinces and armies.</summary>
        public static ResourceLine[] Compute(WorldState world, NationState nation)
        {
            ResourceLine[] lines = new ResourceLine[KindCount];
            for (int k = 0; k < KindCount; k++) lines[k] = new ResourceLine { Kind = (ResourceKind)k };
            if (world == null || nation == null) return lines;

            double owned = 0, held = 0, strength = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Owner == nation.Id)
                {
                    owned += province.Population;
                    if (province.Controller == nation.Id) held += province.Population;
                }
                else if (province.Controller == nation.Id) held += province.Population;
            }
            for (int a = 0; a < world.Armies.Count; a++)
                if (world.Armies[a].Nation == nation.Id) strength += world.Armies[a].Strength;

            // a nation keeps the share of its production that matches the population it still holds
            double share = owned <= 0 ? 1.0 : Math.Min(1.0, held / owned);
            double populationMillions = held / 1000.0;
            for (int k = 0; k < KindCount; k++)
            {
                lines[k].Output = AnnualOutput(nation.Tag, k) / 12.0 * share;
                lines[k].Need = NeedOf((ResourceKind)k, populationMillions, strength);
            }
            return lines;
        }

        /// <summary>What a month of that many people and that much army asks for, in thousand tonnes.</summary>
        public static double NeedOf(ResourceKind kind, double populationMillions, double armyStrength)
        {
            switch (kind)
            {
                case ResourceKind.Oil: return populationMillions * 0.5 + armyStrength / 4000.0;
                case ResourceKind.Coal: return populationMillions * 1.5;
                case ResourceKind.Iron: return populationMillions * 0.8;
                default: return populationMillions * 0.2 + armyStrength / 8000.0;
            }
        }

        public static double RatioOf(ResourceLine[] lines, ResourceKind kind)
        {
            int k = (int)kind;
            return k < 0 || k >= lines.Length ? 1.0 : lines[k].Ratio;
        }

        /// <summary>What coal and iron leave of the factories' output: half without either, full with both.</summary>
        public static double WeaponsMultiplier(ResourceLine[] lines)
        {
            double worst = Math.Min(RatioOf(lines, ResourceKind.Iron), RatioOf(lines, ResourceKind.Coal));
            return 0.55 + 0.45 * worst;
        }

        /// <summary>Coal is what turns the wheels: a shortage thins the goods a province makes.</summary>
        public static double GoodsMultiplier(ResourceLine[] lines)
        {
            return 0.70 + 0.30 * RatioOf(lines, ResourceKind.Coal);
        }

        /// <summary>The province that carries the biggest share of a nation's production of one resource.</summary>
        public static int BiggestProducer(WorldState world, NationState nation, ResourceKind kind)
        {
            if (world == null || nation == null || AnnualOutput(nation.Tag, (int)kind) <= 0) return -1;
            int best = -1; int bestPopulation = -1;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != nation.Id) continue;
                if (province.Population > bestPopulation) { bestPopulation = province.Population; best = p; }
            }
            return best;
        }

        /// <summary>Monthly: the surplus is sold, an oil drought grounds the army, a coal drought freezes the country.</summary>
        public static void Monthly(Simulation simulation)
        {
            WorldState world = simulation.World;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState nation = world.Nations[n];
                if (nation == null || nation.IsDefeated) continue;
                ResourceLine[] lines = Compute(world, nation);

                double income = 0;
                for (int k = 0; k < KindCount; k++)
                    if (lines[k].Output > lines[k].Need) income += (lines[k].Output - lines[k].Need) * PricePerThousand[k];
                if (income >= 1) nation.Treasury = (int)Math.Min(int.MaxValue, nation.Treasury + (long)Math.Round(income));

                double oil = RatioOf(lines, ResourceKind.Oil);
                if (oil < 1)
                {
                    for (int a = 0; a < world.Armies.Count; a++)
                    {
                        Army army = world.Armies[a];
                        if (army.Nation != nation.Id) continue;
                        army.Strength = Math.Max(1, (int)Math.Round(army.Strength * (1.0 - (1.0 - oil) * OilStrengthLoss)));
                    }
                }

                if (RatioOf(lines, ResourceKind.Coal) < CoalUnrestBelow)
                {
                    for (int p = 0; p < world.Provinces.Length; p++)
                    {
                        ProvinceState province = world.Provinces[p];
                        if (province.Controller != nation.Id) continue;
                        province.Unrest = (byte)Math.Min(100, province.Unrest + 1);
                    }
                }
            }
        }

        private static void Add(Dictionary<string, double[]> table, string tag, double oil, double coal, double iron, double rubber)
        {
            table[tag] = new double[] { oil, coal, iron, rubber };
        }

        private static Dictionary<string, double[]> Build()
        {
            Dictionary<string, double[]> t = new Dictionary<string, double[]>(StringComparer.Ordinal);
            // 1936 output, thousand tonnes a year: crude oil, coal, iron ore, natural rubber.
            Add(t, "USA", 148000, 440000, 40000, 0);
            Add(t, "CAN", 1000, 12000, 2000, 0);
            Add(t, "MEX", 5600, 400, 300, 5);
            Add(t, "BRA", 0, 500, 1500, 15);
            Add(t, "ARG", 2400, 200, 0, 0);
            Add(t, "CHL", 0, 1500, 1500, 0);
            Add(t, "PER", 300, 100, 100, 3);
            Add(t, "COL", 2000, 500, 100, 2);
            Add(t, "VEN", 22500, 0, 100, 0);
            Add(t, "BOL", 100, 0, 0, 0);
            Add(t, "GTM", 0, 0, 0, 0);
            Add(t, "HND", 0, 0, 0, 0);
            Add(t, "SLV", 0, 0, 0, 0);
            Add(t, "NIC", 0, 0, 0, 0);
            Add(t, "CRI", 0, 0, 0, 0);
            Add(t, "PAN", 0, 0, 0, 0);
            Add(t, "CUB", 0, 0, 0, 0);
            Add(t, "HTI", 0, 0, 0, 0);
            Add(t, "DOM", 0, 0, 0, 0);
            Add(t, "ECU", 0, 0, 0, 0);
            Add(t, "PRY", 0, 0, 0, 0);
            Add(t, "URY", 0, 0, 0, 0);
            Add(t, "GBR", 0, 232000, 12000, 460);
            Add(t, "IRE", 0, 100, 0, 0);
            Add(t, "FRA", 70, 45000, 38000, 5);
            Add(t, "BEL", 0, 28000, 0, 0);
            Add(t, "NLD", 6000, 12000, 0, 350);
            Add(t, "LUX", 0, 0, 2000, 0);
            Add(t, "CHE", 0, 0, 0, 0);
            Add(t, "ESP", 0, 7000, 5000, 0);
            Add(t, "POR", 0, 300, 100, 0);
            Add(t, "ITA", 100, 1000, 500, 0);
            Add(t, "DEU", 400, 350000, 10000, 0);
            Add(t, "AUT", 0, 300, 200, 0);
            Add(t, "CZS", 50, 25000, 1500, 0);
            Add(t, "POL", 500, 40000, 500, 0);
            Add(t, "HUN", 100, 1000, 300, 0);
            Add(t, "ROM", 7100, 1000, 200, 0);
            Add(t, "BGR", 0, 200, 100, 0);
            Add(t, "YUG", 0, 1500, 500, 0);
            Add(t, "ALB", 100, 0, 0, 0);
            Add(t, "GRC", 0, 100, 100, 0);
            Add(t, "TUR", 0, 2500, 200, 0);
            Add(t, "SUN", 27400, 130000, 26000, 0);
            Add(t, "EST", 0, 0, 0, 0);
            Add(t, "LVA", 0, 0, 0, 0);
            Add(t, "LTU", 0, 0, 0, 0);
            Add(t, "FIN", 0, 0, 100, 0);
            Add(t, "SWE", 0, 500, 11000, 0);
            Add(t, "NOR", 0, 300, 1000, 0);
            Add(t, "DNK", 0, 0, 0, 0);
            Add(t, "ISL", 0, 0, 0, 0);
            Add(t, "EGY", 200, 0, 100, 0);
            Add(t, "ETH", 0, 0, 0, 0);
            Add(t, "YEM", 0, 0, 0, 0);
            Add(t, "SAU", 0, 0, 0, 0);
            Add(t, "IRQ", 4000, 0, 0, 0);
            Add(t, "IRN", 8300, 200, 0, 0);
            Add(t, "AFG", 0, 0, 0, 0);
            Add(t, "RAJ", 300, 25000, 2000, 10);
            Add(t, "NPL", 0, 0, 0, 0);
            Add(t, "BTN", 0, 0, 0, 0);
            Add(t, "MNG", 0, 0, 0, 0);
            Add(t, "CHI", 300, 35000, 3000, 0);
            Add(t, "JAP", 400, 40000, 1000, 0);
            Add(t, "SIA", 0, 0, 0, 45);
            Add(t, "OMN", 0, 0, 0, 0);
            Add(t, "LBR", 0, 0, 0, 5);
            Add(t, "ZAF", 0, 12000, 500, 0);
            Add(t, "AUS", 0, 12000, 1000, 0);
            Add(t, "NZL", 0, 2000, 0, 0);
            Add(t, "AND", 0, 0, 0, 0);
            Add(t, "LIE", 0, 0, 0, 0);
            Add(t, "MCO", 0, 0, 0, 0);
            Add(t, "SMR", 0, 0, 0, 0);
            Add(t, "VAT", 0, 0, 0, 0);
            return t;
        }

        private static Dictionary<string, string> BuildAlias()
        {
            Dictionary<string, string> a = new Dictionary<string, string>(StringComparer.Ordinal);
            // the 2026 map carries modern codes for the same land the 1936 table measures
            string[] soviet = { "RUS", "UKR", "BLR", "KAZ", "UZB", "TKM", "KGZ", "TJK", "GEO", "ARM", "AZE", "MDA", "LVA", "LTU", "EST" };
            for (int i = 0; i < soviet.Length; i++) a[soviet[i]] = "SUN";
            string[] yugoslav = { "SRB", "HRV", "BIH", "SVN", "MKD", "MNE", "XKX" };
            for (int i = 0; i < yugoslav.Length; i++) a[yugoslav[i]] = "YUG";
            string[] czech = { "CZE", "SVK" };
            for (int i = 0; i < czech.Length; i++) a[czech[i]] = "CZS";
            string[] raj = { "IND", "PAK", "BGD", "LKA", "MMR" };
            for (int i = 0; i < raj.Length; i++) a[raj[i]] = "RAJ";
            a["THA"] = "SIA";
            a["JPN"] = "JAP";
            a["CHN"] = "CHI";
            a["TWN"] = "CHI";
            a["KOR"] = "JAP";
            a["PRK"] = "JAP";
            a["DEU"] = "DEU";
            a["GBR"] = "GBR";
            a["NLD"] = "NLD";
            a["IRN"] = "IRN";
            a["TUR"] = "TUR";
            a["SYR"] = "FRA";
            a["LBN"] = "FRA";
            a["DZA"] = "FRA";
            a["MAR"] = "FRA";
            a["TUN"] = "FRA";
            a["VNM"] = "FRA";
            a["IDN"] = "NLD";
            a["MYS"] = "GBR";
            a["SGP"] = "GBR";
            a["NGA"] = "GBR";
            a["GHA"] = "GBR";
            a["KEN"] = "GBR";
            a["SDN"] = "GBR";
            a["IRL"] = "IRE";
            a["SAU"] = "SAU";
            a["ARE"] = "GBR";
            a["KWT"] = "GBR";
            a["QAT"] = "GBR";
            a["ISR"] = "GBR";
            a["JOR"] = "GBR";
            a["PSE"] = "GBR";
            a["LBY"] = "ITA";
            a["ERI"] = "ITA";
            a["SOM"] = "ITA";
            a["ETH"] = "ETH";
            a["GRC"] = "GRC";
            a["BGR"] = "BGR";
            a["ROU"] = "ROM";
            a["HUN"] = "HUN";
            a["AUT"] = "AUT";
            a["CHE"] = "CHE";
            a["BEL"] = "BEL";
            a["LUX"] = "LUX";
            a["DNK"] = "DNK";
            a["NOR"] = "NOR";
            a["SWE"] = "SWE";
            a["FIN"] = "FIN";
            a["ISL"] = "ISL";
            a["ESP"] = "ESP";
            a["PRT"] = "POR";
            a["BRA"] = "BRA";
            a["ARG"] = "ARG";
            a["CHL"] = "CHL";
            a["PER"] = "PER";
            a["COL"] = "COL";
            a["VEN"] = "VEN";
            a["MEX"] = "MEX";
            a["CUB"] = "CUB";
            a["ZAF"] = "ZAF";
            a["AUS"] = "AUS";
            a["NZL"] = "NZL";
            a["EGY"] = "EGY";
            a["IRQ"] = "IRQ";
            a["AFG"] = "AFG";
            a["NPL"] = "NPL";
            a["LBR"] = "LBR";
            return a;
        }
    }
}
