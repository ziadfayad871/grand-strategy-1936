namespace GrandStrategy.Sim.Map
{
    /// <summary>A nation as it exists in the map file for one era. Nation id 0 is the unowned/neutral slot.</summary>
    public sealed class NationDefinition
    {
        public byte Id;
        public string Tag;          // e.g. "EGY", "GER", "SUN" (1936 tags, not modern ISO where they differ)
        public string Name;         // English name used in logs and the server
        public string NameArabic;   // the name the Arabic UI shows
        public byte Red;
        public byte Green;
        public byte Blue;
        public int CapitalProvince;

        public NationDefinition() { }

        public NationDefinition(byte id, string tag, string name, string nameArabic, byte r, byte g, byte b, int capitalProvince)
        {
            Id = id; Tag = tag; Name = name; NameArabic = nameArabic;
            Red = r; Green = g; Blue = b; CapitalProvince = capitalProvince;
        }
    }
}
