/// SplitMix64. Port of src/GrandStrategy.Sim/Core/DeterministicRandom.cs.
///
/// The whole state is one 64-bit integer: it serializes into a save, restores
/// bit-exactly, and the same seed plus the same command sequence always
/// produces the same world.
class DeterministicRandom {
  // 0x9E3779B97F4A7C15 unsigned, written signed because Dart has no unsigned 64-bit literals.
  static const int gamma = -7046029254386353131;

  int _state;

  DeterministicRandom(this._state);

  int get state => _state;
  set state(int value) => _state = value;

  int nextULong() {
    _state = _state + gamma;
    int z = _state;
    z = (z ^ (z >>> 30)) * -4658895280553007687;
    z = (z ^ (z >>> 27)) * -7723592293110705685;
    return z ^ (z >>> 31);
  }

  int nextUInt() {
    return (nextULong() >>> 32) & 0xFFFFFFFF;
  }

  /// Uniform in [0, 1). 53 bits of mantissa, never returns 1.0.
  double nextDouble() {
    return (nextULong() >>> 11) * (1.0 / 9007199254740992.0);
  }

  /// Uniform integer in [minInclusive, maxExclusive).
  int nextInt(int minInclusive, int maxExclusive) {
    if (maxExclusive <= minInclusive) return minInclusive;
    final int range = maxExclusive - minInclusive;
    // 2^64 mod range = ((2^63 - 1) % range * 2 + 2) % range
    final int rem = (((0x7FFFFFFFFFFFFFFF % range) * 2) + 2) % range;
    int value;
    if (rem == 0) {
      do {
        value = nextULong();
      } while (false);
    } else {
      do {
        value = nextULong();
      } while (value >= -rem);
    }
    // unsigned(value) % range, where unsigned(v) = v + 2^64 and 2^64 = rem (mod range)
    final int mod = (value + rem) % range;
    return minInclusive + mod;
  }

  /// A child stream for one subsystem. Deriving it from the parent advances
  /// the parent, so callers must always derive in the same order.
  DeterministicRandom fork(int streamId) {
    final int parent = nextULong();
    return DeterministicRandom(parent ^ (streamId * gamma));
  }
}
