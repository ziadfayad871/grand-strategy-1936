using System;

namespace GrandStrategy.Sim.World
{
    /// <summary>
    /// A nuclear programme is late-game industry, not a button: it needs real factories behind it, every step of
    /// research is paid for out of the treasury, and a finished warhead is one strike that costs the world's
    /// goodwill. The numbers are deliberately slow so a programme is a decision, not a formality.
    /// </summary>
    public static class Nuclear
    {
        /// <summary>Provinces with a civilian factory the programme needs before it can even be funded.</summary>
        public const int RequiredFactories = 3;
        public const int FundCost = 60;
        public const int ProgressPerFunding = 8;
        public const int ReadyAt = 100;

        public const string NameArabic = "البرنامج النووي";

        /// <summary>What the programme changes once it is ready, for the screen to say plainly.</summary>
        public const string EffectArabic = "قنبلة واحدة تمسح بناء الولاية وتنصّف سكانها";

        public static int FactoriesHeld(WorldState world, byte nation)
        {
            int count = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != nation) continue;
                if (province.Building == (byte)Economy.BuildingKind.CivilianFactory) count++;
            }
            return count;
        }

        /// <summary>True when the nation has the industry to start. The reason is written for the screen, so a
        /// disabled button says why instead of vanishing.</summary>
        public static bool PrerequisiteMet(WorldState world, NationState nation, out string reason)
        {
            if (nation == null) { reason = "مفيش دولة"; return false; }
            if (nation.HasWarhead) { reason = "عندك قنبلة جاهزة بالفعل"; return false; }
            if (nation.NuclearProgress >= ReadyAt) { reason = "البرنامج خلص ومستني الضربة"; return false; }
            int factories = FactoriesHeld(world, nation.Id);
            if (factories < RequiredFactories)
            {
                reason = "محتاج " + ArabicNumber(RequiredFactories) + " ولايات فيها مصنع مدني، عندك " + ArabicNumber(factories);
                return false;
            }
            reason = "";
            return true;
        }

        private static string ArabicNumber(int value) { return value.ToString(System.Globalization.CultureInfo.InvariantCulture); }
    }
}
