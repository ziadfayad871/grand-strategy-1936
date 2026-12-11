namespace GrandStrategy.Sim.Core
{
    /// <summary>FNV-1a 64 bit. Used for map and save checksums so a corrupted file is caught, never half-loaded.</summary>
    public static class Hashing
    {
        public const ulong FnvOffsetBasis = 14695981039346656037UL;
        public const ulong FnvPrime = 1099511628211UL;

        public static ulong Fnv1a64(byte[] data) => Fnv1a64(data, 0, data.Length);

        public static ulong Fnv1a64(byte[] data, int offset, int length)
        {
            ulong hash = FnvOffsetBasis;
            for (int i = offset; i < offset + length; i++)
            {
                hash ^= data[i];
                hash *= FnvPrime;
            }
            return hash;
        }

        public static ulong Combine(ulong a, ulong b)
        {
            ulong hash = FnvOffsetBasis;
            for (int i = 0; i < 8; i++)
            {
                hash ^= (byte)(a >> (i * 8));
                hash *= FnvPrime;
            }
            for (int i = 0; i < 8; i++)
            {
                hash ^= (byte)(b >> (i * 8));
                hash *= FnvPrime;
            }
            return hash;
        }
    }
}
