using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Map;

namespace GrandStrategy.Sim.World
{
    /// <summary>What kind of body this is. The kind decides which effects the systems read.</summary>
    public static class OrganizationKind
    {
        public const byte Universal = 1;    // الأمم المتحدة: عضوية شبه عالمية، وعقوبات
        public const byte Financial = 2;    // الصندوق والبنك: تمويل
        public const byte Trade = 3;        // التجارة العالمية: ميزة تجارية
        public const byte Regional = 4;     // الاتحاد الأوروبي، الجامعة العربية، الاتحاد الأفريقي، آسيان
        public const byte Commodity = 5;    // أوبك
        public const byte Political = 6;    // بريكس، العشرين
        public const byte Historical = 7;   // عصبة الأمم في ١٩٣٦
    }

    /// <summary>
    /// An international body with real members. Membership is fixed from the table for the map's era at world
    /// creation, and the systems read it: members get the trade and stability effects, a member that attacks
    /// another member of the same regional body loses its seat, and the universal body can sanction an aggressor.
    ///
    /// Membership figures were checked against each organization's own published list on 11 December 2026:
    /// UN 193 members (un.org/en/about-us/member-states), IMF 191 (imf.org members-and-quotas, updated
    /// 10 December 2026), World Bank IBRD 189 (worldbank.org/en/about/leadership/members), WTO 166 (WTO Annual
    /// Report 2026), OPEC 11 after the UAE left on 1 May 2026, BRICS 11 (brics2026.gov.in), G20 19 countries plus
    /// the EU and the AU, ASEAN 11 with Timor-Leste admitted 26 October 2025, African Union 55 with six
    /// suspensions in 2026, Arab League 22 with Syria back in 2025, EU 27, and the League of Nations roster as it
    /// stood in 1936. docs/orgs-and-debt-plan.md carries the full source list.
    ///
    /// For the near-universal bodies the membership is the scenario's sovereign states minus a documented list of
    /// dependencies and non-members, because the world carries 236 territories and not the 193 UN delegations.
    /// The screen shows the count the game actually has, never the published figure it does not match.
    /// </summary>
    public sealed class Organization
    {
        public string Id;               // "UN", "IMF", "EU" ... stable across saves
        public string NameArabic;
        public byte Kind;
        public string FoundedNote;      // «تأسست ١٩٤٥»
        public double TradeBonus;       // added to the member's tax income, 0.08 = +8%
        public int StabilityBonus;      // stability points per month for a member
        public bool CanSanction;
        public List<byte> Members = new List<byte>();
        public List<byte> Suspended = new List<byte>();
        /// <summary>Members under this body's sanctions: set by OrganizationSystem, saved with the world.</summary>
        public List<byte> Sanctioned = new List<byte>();

        public bool Contains(byte nation) { return Members.Contains(nation); }
        public bool IsSuspended(byte nation) { return Suspended.Contains(nation); }
    }

    public static class Organizations
    {
        /// <summary>Territories and dependencies in the 2026 world that do not hold a seat of their own at the
        /// United Nations. Kosovo, Taiwan and Palestine are not full members either, and Western Sahara is not.</summary>
        private static readonly string[] NotSovereign2026 =
        {
            "ABW", "AIA", "ALD", "ASM", "ATF", "BLM", "BMU", "COK", "CUW", "CYM", "CYN", "FLK", "FRO", "GGY",
            "GIB", "GRL", "GUM", "HKG", "IMN", "JEY", "MAC", "MAF", "MNP", "MSR", "NCL", "NFK", "NIU", "PCN",
            "PRI", "PYF", "SHN", "SPM", "SXM", "TCA", "VGB", "VIR", "WLF", "KOS", "TWN", "PSX", "SAH",
            // Somaliland: the scenario carries it as its own entity, and it holds no seat at the United Nations
            "SOL"
        };

        /// <summary>Sovereign states that are not IMF members (both left: Cuba in 1964, North Korea never joined).</summary>
        private static readonly string[] NotImf = { "CUB", "PRK" };

        /// <summary>The states outside the World Bank: the two outside the IMF, plus Monaco, Liechtenstein and
        /// Andorra, which never joined the Bank. Kosovo is a Bank member without a UN seat, which is why the Bank
        /// counts 189 against the Fund's 191.</summary>
        private static readonly string[] NotWorldBank = { "CUB", "PRK", "MCO", "LIE", "AND" };
        private static readonly string[] WorldBankExtra = { "KOS" };

        private static readonly string[] Eu27 =
        {
            "AUT", "BEL", "BGR", "HRV", "CYP", "CZE", "DNK", "EST", "FIN", "FRA", "DEU", "GRC", "HUN", "IRL",
            "ITA", "LVA", "LTU", "LUX", "MLT", "NLD", "POL", "PRT", "ROU", "SVK", "SVN", "ESP", "SWE"
        };

        /// <summary>OPEC in December 2026: eleven members. The UAE left on 1 May 2026 and Angola in 2024.</summary>
        private static readonly string[] Opec11 =
        {
            "DZA", "COG", "GNQ", "GAB", "IRN", "IRQ", "KWT", "LBY", "NGA", "SAU", "VEN"
        };

        /// <summary>BRICS full members in 2026, per the Indian presidency's own list.</summary>
        private static readonly string[] Brics11 =
        {
            "BRA", "CHN", "EGY", "ETH", "IND", "IDN", "IRN", "RUS", "SAU", "ZAF", "ARE"
        };

        /// <summary>The nineteen countries of the G20. The European Union and the African Union sit at the same
        /// table as bodies, and both are in this list as organizations in their own right.</summary>
        private static readonly string[] G20Countries =
        {
            "ARG", "AUS", "BRA", "CAN", "CHN", "FRA", "DEU", "IND", "IDN", "ITA", "JPN", "KOR", "MEX", "RUS",
            "SAU", "ZAF", "TUR", "GBR", "USA"
        };

        /// <summary>ASEAN with Timor-Leste, admitted on 26 October 2025.</summary>
        private static readonly string[] Asean11 =
        {
            "BRN", "KHM", "IDN", "LAO", "MYS", "MMR", "PHL", "SGP", "THA", "VNM", "TLS"
        };

        private static readonly string[] ArabLeague22 =
        {
            "DZA", "BHR", "COM", "DJI", "EGY", "IRQ", "JOR", "KWT", "LBN", "LBY", "MRT", "MAR", "OMN", "PSX",
            "QAT", "SAU", "SOM", "SDN", "SYR", "TUN", "ARE", "YEM"
        };

        /// <summary>Every African state in the world plus the Sahrawi Arab Democratic Republic.</summary>
        private static readonly string[] AfricanUnion55 =
        {
            "AGO", "BDI", "BEN", "BFA", "BWA", "CAF", "CIV", "CMR", "COD", "COG", "COM", "CPV", "DJI", "DZA",
            "EGY", "ERI", "ETH", "GAB", "GHA", "GIN", "GMB", "GNB", "GNQ", "KEN", "LBR", "LBY", "LSO", "MAR",
            "MDG", "MLI", "MRT", "MUS", "MWI", "MOZ", "NAM", "NER", "NGA", "RWA", "SDN", "SDS", "SEN", "SLE",
            "SOM", "STP", "SWZ", "SYC", "TCD", "TGO", "TUN", "TZA", "UGA", "SAH", "ZAF", "ZMB", "ZWE"
        };

        /// <summary>Six members were suspended in 2026 after coups, per the Union's own record.</summary>
        private static readonly string[] AfricanUnionSuspended2026 = { "MLI", "SDN", "BFA", "NER", "MDG", "GNB" };

        /// <summary>League of Nations membership as it stood in 1936. Germany (1933), Japan (1933), Brazil (1926),
        /// Costa Rica (1924), Paraguay (1935), Guatemala, Honduras and Nicaragua (1936) had left; Egypt joined in
        /// 1937 and so is not a member of this world.</summary>
        private static readonly string[] LeagueOfNations1936 =
        {
            "AFG", "ALB", "AUS", "AUT", "BEL", "BGR", "BOL", "CAN", "CHE", "CHI", "CHL", "COL", "CUB", "CZS",
            "DNK", "DOM", "ECU", "ESP", "EST", "ETH", "FIN", "FRA", "GBR", "GRC", "HTI", "HUN", "RAJ", "IRN",
            "IRQ", "IRE", "ITA", "LVA", "LBR", "LTU", "LUX", "MEX", "NLD", "NOR", "NZL", "PAN", "PER", "POL",
            "POR", "ROM", "SIA", "SLV", "SUN", "SWE", "TUR", "URY", "VEN", "YUG", "ZAF"
        };

        /// <summary>The Bank for International Settlements, founded in 1930 and still the central bankers' bank.</summary>
        private static readonly string[] Bis1936 = { "BEL", "FRA", "DEU", "ITA", "GBR", "JAP", "CHE", "SWE", "NLD" };

        /// <summary>Builds this era's organizations, dropping any member the map does not carry and any body left
        /// with fewer than two members.</summary>
        public static List<Organization> Build(ProvinceMap map)
        {
            List<Organization> result = new List<Organization>();
            if (Is1936(map))
            {
                Add(result, map, "LON", "League of Nations", OrganizationKind.Historical, "Founded 1920", 0.05, 1, false,
                    LeagueOfNations1936, null);
                Add(result, map, "BIS", "Bank for International Settlements", OrganizationKind.Financial, "Founded 1930", 0.0, 1, false,
                    Bis1936, null);
                return result;
            }

            List<string> sovereigns = Sovereigns(map);
            Add(result, map, "UN", "United Nations", OrganizationKind.Universal, "Founded 1945", 0.0, 1, true,
                sovereigns.ToArray(), null);
            Add(result, map, "IMF", "International Monetary Fund", OrganizationKind.Financial, "Founded 1944", 0.0, 1, false,
                Without(sovereigns, NotImf), null);
            Add(result, map, "WB", "World Bank", OrganizationKind.Financial, "Founded 1944", 0.0, 1, false,
                Without(sovereigns, NotWorldBank), null, WorldBankExtra);
            // منظمة التجارة العالمية مش في النسخة دي: العدد المنشور ١٦٦ = ١٦٢ دولة عضو في الأمم المتحدة + الاتحاد
            // الأوروبي وهونج كونج وماكاو وتايوان. قائمة غير الأعضاء الـ٣١ لازم تتأكد من سجل المنظمة نفسه قبل ما
            // تتحط، وعرض رقم أقل أو أكبر من الحقيقي أسوأ من عدم العرض.
            Add(result, map, "EU", "European Union", OrganizationKind.Regional, "Founded 1993", 0.12, 1, false,
                Eu27, null);
            Add(result, map, "OPEC", "OPEC", OrganizationKind.Commodity, "Founded 1960", 0.10, 0, false,
                Opec11, null);
            Add(result, map, "BRICS", "BRICS", OrganizationKind.Political, "Founded 2009", 0.04, 0, false,
                Brics11, null);
            Add(result, map, "G20", "G20", OrganizationKind.Political, "Founded 1999", 0.05, 0, false,
                G20Countries, null);
            Add(result, map, "ASEAN", "ASEAN", OrganizationKind.Regional, "Founded 1967", 0.05, 0, false,
                Asean11, null);
            Add(result, map, "AL", "Arab League", OrganizationKind.Regional, "Founded 1945", 0.05, 0, false,
                ArabLeague22, null);
            Add(result, map, "AU", "African Union", OrganizationKind.Regional, "Founded 2002", 0.05, 0, false,
                AfricanUnion55, AfricanUnionSuspended2026);
            return result;
        }

        /// <summary>Every nation in this world that holds its own seat at the United Nations, by tag.</summary>
        private static List<string> Sovereigns(ProvinceMap map)
        {
            List<string> result = new List<string>();
            for (int i = 1; i < map.Nations.Length; i++)
            {
                string tag = map.Nations[i].Tag;
                if (string.IsNullOrEmpty(tag)) continue;
                bool territory = false;
                for (int d = 0; d < NotSovereign2026.Length; d++)
                    if (string.Equals(NotSovereign2026[d], tag, StringComparison.OrdinalIgnoreCase)) { territory = true; break; }
                if (!territory) result.Add(tag);
            }
            return result;
        }

        private static string[] Without(List<string> from, string[] excluded)
        {
            List<string> result = new List<string>();
            for (int i = 0; i < from.Count; i++)
            {
                bool skip = false;
                for (int e = 0; e < excluded.Length; e++)
                    if (string.Equals(excluded[e], from[i], StringComparison.OrdinalIgnoreCase)) { skip = true; break; }
                if (!skip) result.Add(from[i]);
            }
            return result.ToArray();
        }

        private static void Add(List<Organization> into, ProvinceMap map, string id, string name, byte kind,
            string founded, double tradeBonus, int stabilityBonus, bool canSanction, string[] tags, string[] suspendedTags,
            string[] extraTags = null)
        {
            Organization organization = new Organization
            {
                Id = id,
                NameArabic = name,
                Kind = kind,
                FoundedNote = founded,
                TradeBonus = tradeBonus,
                StabilityBonus = stabilityBonus,
                CanSanction = canSanction
            };
            for (int i = 0; i < tags.Length; i++)
            {
                int nation = map.FindNationByTag(tags[i]);
                if (nation <= 0) continue;
                if (!organization.Members.Contains((byte)nation)) organization.Members.Add((byte)nation);
            }
            if (extraTags != null)
            {
                for (int i = 0; i < extraTags.Length; i++)
                {
                    int nation = map.FindNationByTag(extraTags[i]);
                    if (nation <= 0) continue;
                    if (!organization.Members.Contains((byte)nation)) organization.Members.Add((byte)nation);
                }
            }
            if (suspendedTags != null)
            {
                for (int i = 0; i < suspendedTags.Length; i++)
                {
                    int nation = map.FindNationByTag(suspendedTags[i]);
                    if (nation <= 0) continue;
                    if (organization.Members.Contains((byte)nation) && !organization.Suspended.Contains((byte)nation))
                        organization.Suspended.Add((byte)nation);
                }
            }
            if (organization.Members.Count >= 2) into.Add(organization);
        }

        private static bool Is1936(ProvinceMap map)
        {
            return !string.IsNullOrEmpty(map.Era) && map.Era.IndexOf("1936", StringComparison.Ordinal) >= 0;
        }
    }
}
