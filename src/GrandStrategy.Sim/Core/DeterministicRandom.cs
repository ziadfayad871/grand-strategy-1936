using System;

namespace GrandStrategy.Sim.Core
{
    /// <summary>
    /// SplitMix64. Chosen over System.Random because its whole state is one ulong: it serializes into a save,
    /// restores bit-exactly, and the same seed plus the same command sequence always produces the same world.
    /// Never use UnityEngine.Random or System.Random anywhere in the simulation.
    /// </summary>
    public sealed class DeterministicRandom
    {
        private const ulong Gamma = 0x9E3779B97F4A7C15UL;
        private ulong _state;

        public DeterministicRandom(ulong seed)
        {
            _state = seed;
        }

        public ulong State
        {
            get { return _state; }
            set { _state = value; }
        }

        public ulong NextULong()
        {
            _state += Gamma;
            ulong z = _state;
            z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
            z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
            return z ^ (z >> 31);
        }

        public uint NextUInt()
        {
            return (uint)(NextULong() >> 32);
        }

        /// <summary>Uniform in [0, 1). 53 bits of mantissa, never returns 1.0.</summary>
        public double NextDouble()
        {
            return (NextULong() >> 11) * (1.0 / 9007199254740992.0);
        }

        /// <summary>Uniform integer in [minInclusive, maxExclusive).</summary>
        public int NextInt(int minInclusive, int maxExclusive)
        {
            if (maxExclusive <= minInclusive) return minInclusive;
            ulong range = (ulong)((long)maxExclusive - minInclusive);
            ulong limit = ulong.MaxValue - (ulong.MaxValue % range);
            ulong value;
            do { value = NextULong(); } while (value >= limit);
            return (int)(minInclusive + (long)(value % range));
        }

        /// <summary>
        /// A child stream for one subsystem (nation AI, espionage, events). Deriving it from the parent advances
        /// the parent, so callers must always derive in the same order: the derivation is part of the deterministic stream.
        /// </summary>
        public DeterministicRandom Fork(ulong streamId)
        {
            ulong parent = NextULong();
            return new DeterministicRandom(parent ^ (streamId * Gamma));
        }
    }
}
