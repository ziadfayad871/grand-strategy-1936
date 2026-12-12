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
        Administration = 7,
        Walls = 8,
        Roads = 9,
        Railway = 10,
        Barracks = 11,
        Dam = 12
    }

    /// <summary>How the catalogue is grouped in the build list.</summary>
    public enum BuildingCategory : byte
    {
        Economy = 0,
        Military = 1,
        Infrastructure = 2,
        Civic = 3
    }

    public sealed class BuildingSpec
    {
        public BuildingKind Kind;
        public string NameArabic;
        public string NameEn;          // the English label the interface shows
        public int Cost;
        public int Months;
        public double Food;
        public double Water;
        public double Goods;
        public double Weapons;
        public double Trade;
        public double Tax;
        public bool NeedsCoast;
        public BuildingCategory Category;
        public string CategoryArabic;      // the group heading in the build list
        public string CategoryEn;
        public double Movement;            // march speed bonus for armies entering this province, as a fraction
        public int Defense;                // fortification points granted when it is finished
        public int NeedsPopulation;        // thousands of people the province must already have
    }

    public static class Buildings
    {
        public static readonly BuildingSpec[] All = new BuildingSpec[]
        {
            new BuildingSpec { Kind = BuildingKind.Farm, NameArabic = "مزرعة", NameEn = "Farm", Cost = 40, Months = 4, Food = 0.6,
                Category = BuildingCategory.Economy, CategoryEn = "Economy" },
            new BuildingSpec { Kind = BuildingKind.WaterWorks, NameArabic = "محطة مياه", NameEn = "Water Works", Cost = 45, Months = 5, Water = 0.6,
                Category = BuildingCategory.Economy, CategoryEn = "Economy" },
            new BuildingSpec { Kind = BuildingKind.CivilianFactory, NameArabic = "مصنع مدني", NameEn = "Civilian Factory", Cost = 70, Months = 6, Goods = 0.8,
                Category = BuildingCategory.Economy, CategoryEn = "Economy" },
            new BuildingSpec { Kind = BuildingKind.Market, NameArabic = "سوق", NameEn = "Market", Cost = 55, Months = 5, Goods = 0.15, Trade = 0.4,
                Category = BuildingCategory.Economy, CategoryEn = "Economy" },
            new BuildingSpec { Kind = BuildingKind.Port, NameArabic = "ميناء", NameEn = "Port", Cost = 90, Months = 8, Goods = 0.2, Trade = 0.6,
                NeedsCoast = true, Category = BuildingCategory.Economy, CategoryEn = "Economy" },
            new BuildingSpec { Kind = BuildingKind.MilitaryIndustry, NameArabic = "صناعة عسكرية", NameEn = "Military Industry", Cost = 85, Months = 7,
                Weapons = 0.8, Category = BuildingCategory.Military, CategoryEn = "Military" },
            new BuildingSpec { Kind = BuildingKind.Barracks, NameArabic = "ثكنة", NameEn = "Barracks", Cost = 60, Months = 5, Defense = 3,
                Category = BuildingCategory.Military, CategoryEn = "Military" },
            new BuildingSpec { Kind = BuildingKind.Roads, NameArabic = "طرق", NameEn = "Roads", Cost = 45, Months = 4, Movement = 0.5,
                Category = BuildingCategory.Infrastructure, CategoryEn = "Infrastructure" },
            new BuildingSpec { Kind = BuildingKind.Railway, NameArabic = "سكة حديد", NameEn = "Railway", Cost = 80, Months = 8, Movement = 1.0,
                NeedsPopulation = 500, Category = BuildingCategory.Infrastructure, CategoryEn = "Infrastructure" },
            new BuildingSpec { Kind = BuildingKind.Dam, NameArabic = "سد", NameEn = "Dam", Cost = 130, Months = 10, Goods = 0.5,
                NeedsPopulation = 300, Category = BuildingCategory.Infrastructure, CategoryEn = "Infrastructure" },
            new BuildingSpec { Kind = BuildingKind.Walls, NameArabic = "أسوار", NameEn = "Walls", Cost = 65, Months = 6, Defense = 5,
                Category = BuildingCategory.Civic, CategoryEn = "Civic" },
            new BuildingSpec { Kind = BuildingKind.Administration, NameArabic = "Local Administration", NameEn = "Local Administration", Cost = 50, Months = 5, Tax = 0.25,
                Category = BuildingCategory.Civic, CategoryEn = "Civic" }
        };

        public static BuildingSpec Of(BuildingKind kind)
        {
            for (int i = 0; i < All.Length; i++) if (All[i].Kind == kind) return All[i];
            return null;
        }

        /// <summary>Arabic heading for a category, used by the build list.</summary>
        public static string CategoryName(BuildingCategory category)
        {
            switch (category)
            {
                case BuildingCategory.Economy: return "اقتصاد";
                case BuildingCategory.Military: return "عسكري";
                case BuildingCategory.Infrastructure: return "بنية تحتية";
                default: return "مدني";
            }
        }

        /// <summary>The march speed bonus a province's building gives an army entering it.</summary>
        public static double MovementBonus(byte building)
        {
            BuildingSpec spec = Of((BuildingKind)building);
            return spec == null ? 0 : spec.Movement;
        }

        public static string NameOf(BuildingKind kind)
        {
            BuildingSpec spec = Of(kind);
            return spec == null ? "Nothing" : spec.NameArabic;
        }
    }
}
