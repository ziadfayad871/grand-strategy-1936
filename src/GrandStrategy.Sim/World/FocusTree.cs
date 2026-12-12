using System;

namespace GrandStrategy.Sim.World
{
    /// <summary>One national focus: a line of policy a nation commits months to, in one of three paths.</summary>
    public sealed class Focus
    {
        public int Id;
        public string NameAr;
        public byte Path;        // 0 industrial, 1 military, 2 diplomatic
        public int Months;
        public int Requires;     // the focus that has to be finished first, 0 for none
        public string EffectAr;
        public int Treasury;
        public int Manpower;
        public int Weapons;
        public int Stability;
        public int ArmyMorale;
        public int ArmyStrength;
        public int Relation;
        public int Research;
    }

    /// <summary>
    /// The three paths a nation can push down: industry, the army, and diplomacy. Each focus costs months and pays
    /// in something the simulation already counts, so the tree is a choice of where the country spends its time.
    /// </summary>
    public static class FocusTree
    {
        public const byte Industrial = 0;
        public const byte Military = 1;
        public const byte Diplomatic = 2;

        public static readonly Focus[] All =
        {
            new Focus { Id = 1, NameAr = "خطة التصنيع", Path = Industrial, Months = 3, Requires = 0,
                EffectAr = "+120 خزانة و+2 قوة بشرية", Treasury = 120, Manpower = 2000 },
            new Focus { Id = 2, NameAr = "مصانع الأسلحة", Path = Industrial, Months = 3, Requires = 1,
                EffectAr = "+40 سلاح", Weapons = 40 },
            new Focus { Id = 3, NameAr = "السكك والطرق", Path = Industrial, Months = 4, Requires = 2,
                EffectAr = "+250 خزانة", Treasury = 250 },
            new Focus { Id = 4, NameAr = "التجنيد العام", Path = Military, Months = 3, Requires = 0,
                EffectAr = "+4 قوة بشرية", Manpower = 4000 },
            new Focus { Id = 5, NameAr = "تدريب مكثف", Path = Military, Months = 3, Requires = 4,
                EffectAr = "معنويات كل جيش +10", ArmyMorale = 10 },
            new Focus { Id = 6, NameAr = "قيادة أركان", Path = Military, Months = 4, Requires = 5,
                EffectAr = "قوة كل جيش +2", ArmyStrength = 2000 },
            new Focus { Id = 7, NameAr = "دبلوماسية نشطة", Path = Diplomatic, Months = 3, Requires = 0,
                EffectAr = "العلاقات مع الكل +8", Relation = 8 },
            new Focus { Id = 8, NameAr = "قروض خارجية", Path = Diplomatic, Months = 3, Requires = 7,
                EffectAr = "+200 خزانة", Treasury = 200 },
            new Focus { Id = 9, NameAr = "التحالفات", Path = Diplomatic, Months = 4, Requires = 8,
                EffectAr = "+10 استقرار", Stability = 10 }
        };

        public static Focus ById(int id)
        {
            for (int i = 0; i < All.Length; i++) if (All[i].Id == id) return All[i];
            return null;
        }

        public static string PathName(byte path)
        {
            if (path == Military) return "عسكري";
            if (path == Diplomatic) return "دبلوماسي";
            return "صناعي";
        }
    }
}
