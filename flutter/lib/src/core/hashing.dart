/// FNV-1a 64 bit. Port of src/GrandStrategy.Sim/Core/Hashing.cs.
///
/// Arithmetic wraps at 64 bits in the Dart VM, which is the same as C#'s
/// unchecked ulong arithmetic.
class Hashing {
  // 0xcbf29ce484222325 unsigned, written signed (Dart has no unsigned 64-bit literals).
  static const int fnvOffsetBasis = -3750763034362895579;
  static const int fnvPrime = 1099511628211; // 0x100000001b3

  static int fnv1a64(List<int> data, [int offset = 0, int? length]) {
    final int n = length ?? data.length;
    int hash = fnvOffsetBasis;
    for (int i = offset; i < offset + n; i++) {
      hash = (hash ^ (data[i] & 0xFF)) * fnvPrime;
    }
    return hash;
  }
}
