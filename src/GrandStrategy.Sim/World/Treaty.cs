namespace GrandStrategy.Sim.World
{
    public enum TreatyKind : byte
    {
        Alliance = 1,
        NonAggression = 2,
        Peace = 3,
        Trade = 4,
        Tribute = 5,
        Truce = 6          // a ceasefire: the fighting stops, nobody gives up ground, and a new war waits for it to end
    }

    /// <summary>A standing agreement between two nations. Breaking one is recorded and remembered.</summary>
    public sealed class Treaty
    {
        public int Id;
        public TreatyKind Kind;
        public byte A;
        public byte B;
        public long SinceTick;
        public long ExpiryTick;   // -1 for open ended
        public byte BrokenBy;     // 255 when intact
        public long BrokenTick;

        public bool IsBroken { get { return BrokenBy != 255; } }

        public bool Involves(byte nation) { return A == nation || B == nation; }

        public byte Other(byte nation) { return A == nation ? B : A; }

        public bool IsActive(long tick)
        {
            if (IsBroken) return false;
            if (ExpiryTick >= 0 && tick > ExpiryTick) return false;
            return true;
        }
    }
}
