using System;

namespace GrandStrategy.Sim.Economy
{
    /// <summary>
    /// The building set. Each one changes what a province produces: farms feed the population, water works keep it
    /// healthy, civilian industry makes goods, military industry makes weapons, ports move goods for trade, markets
    /// turn surplus into money and administration makes the province worth taxing.
    /// </summary>
    public enum BuildingKind : byte
    {
        None = 0,
        Farm = 1,
        WaterWorks = 2,
        CivilianFactory = 3,
        MilitaryIndustry = 4,
        Port = 5,
        Market = 6,
        Administration = 7
    }

    public sealed class BuildingSpec
    {
        public BuildingKind Kind;
        public string NameArabic;
        public int Cost;
        public int Months;
        public double Food;
        public double Water;
        public double Goods;
        public double Weapons;
        public double Trade;
        public double Tax;
        public bool NeedsCoast;
    }

    public static class Buildings
    {
        private static readonly BuildingSpec[] All = new BuildingSpec[]
        {
            new BuildingSpec { Kind = BuildingKind.Farm, NameArabic = "مزرعة", Cost = 40, Months = 4, Food = 0.6 },
            new BuildingSpec { Kind = BuildingKind.WaterWorks, NameArabic = "شبكة مياه", Cost = 45, Months = 5, Water = 0.6 },
            new BuildingSpec { Kind = BuildingKind.CivilianFactory, NameArabic = "مصنع مدني", Cost = 70, Months = 6, Goods = 0.8 },
            new BuildingSpec { Kind = BuildingKind.MilitaryIndustry, NameArabic = "صناعة عسكرية", Cost = 85, Months = 7, Weapons = 0.8 },
            new BuildingSpec { Kind = BuildingKind.Port, NameArabic = "ميناء", Cost = 90, Months = 8, Goods = 0.2, Trade = 0.6, NeedsCoast = true },
            new BuildingSpec { Kind = BuildingKind.Market, NameArabic = "سوق", Cost = 55, Months = 5, Goods = 0.15, Trade = 0.4 },
            new BuildingSpec { Kind = BuildingKind.Administration, NameArabic = "إدارة محلية", Cost = 50, Months = 5, Tax = 0.25 }
        };

        public static BuildingSpec Of(BuildingKind kind)
        {
            for (int i = 0; i < All.Length; i++) if (All[i].Kind == kind) return All[i];
            return null;
        }

        public static string NameOf(BuildingKind kind)
        {
            BuildingSpec spec = Of(kind);
            return spec == null ? "لا شيء" : spec.NameArabic;
        }
    }
}
