import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imperium/src/core/deterministic_random.dart';
import 'package:imperium/src/core/game_time.dart';
import 'package:imperium/src/core/hashing.dart';
import 'package:imperium/src/serialization/byte_io.dart';

void main() {
  test('DeterministicRandom_IsStable_AndForksAdvanceTheParent', () {
    final DeterministicRandom a = DeterministicRandom(1936);
    final DeterministicRandom b = DeterministicRandom(1936);
    final List<int> first = List<int>.generate(10, (_) => a.nextULong());
    final List<int> second = List<int>.generate(10, (_) => b.nextULong());
    expect(first, second);

    final DeterministicRandom parent = DeterministicRandom(42);
    final DeterministicRandom child1 = parent.fork(1);
    expect(parent.state, isNot(42), reason: 'deriving a child advances the parent');
    final DeterministicRandom parent2 = DeterministicRandom(42);
    final DeterministicRandom child2 = parent2.fork(1);
    expect(child1.nextULong(), child2.nextULong());

    final DeterministicRandom r = DeterministicRandom(7);
    for (int i = 0; i < 1000; i++) {
      final int v = r.nextInt(3, 11);
      expect(v, inInclusiveRange(3, 10));
      final double d = r.nextDouble();
      expect(d, greaterThanOrEqualTo(0.0));
      expect(d, lessThan(1.0));
    }
  });

  test('Hashing_Fnv1a64_MatchesTheKnownVector', () {
    // FNV-1a 64 of the ASCII string "a" is 0xaf63dc4c8601ec8c.
    final int hash = Hashing.fnv1a64('a'.codeUnits);
    // 0xaf63dc4c8601ec8c unsigned is negative as a signed 64-bit int.
    expect(BigInt.from(hash).toUnsigned(64).toRadixString(16).padLeft(16, '0'), 'af63dc4c8601ec8c');
  });

  test('ByteWriter_AndByteReader_AreSymmetric', () {
    final ByteWriter w = ByteWriter(4);
    w.writeByte(0xFE);
    w.writeBool(true);
    w.writeUInt16(0xBEEF);
    w.writeInt32(-123456789);
    w.writeInt64(-9007199254740993);
    w.writeUInt64(0xFFFFFFFFFFFFFFFF);
    w.writeDouble(3.141592653589793);
    w.writeSingle(1.5);
    w.writeVarInt(0);
    w.writeVarInt(-1);
    w.writeVarInt(300);
    w.writeVarInt(-1234567);
    w.writeVarUInt(0xFFFFFFFF);
    w.writeString('مصر 1936');
    w.writeString(null);

    final ByteReader r = ByteReader(w.toArray());
    expect(r.readByte(), 0xFE);
    expect(r.readBool(), isTrue);
    expect(r.readUInt16(), 0xBEEF);
    expect(r.readInt32(), -123456789);
    expect(r.readInt64(), -9007199254740993);
    expect(r.readUInt64(), -1);
    expect(r.readDouble(), 3.141592653589793);
    expect(r.readSingle(), 1.5);
    expect(r.readVarInt(), 0);
    expect(r.readVarInt(), -1);
    expect(r.readVarInt(), 300);
    expect(r.readVarInt(), -1234567);
    expect(r.readVarUInt(), 0xFFFFFFFF);
    expect(r.readString(), 'مصر 1936');
    expect(r.readString(), isNull);
    expect(r.atEnd, isTrue);
  });

  test('ByteWriter_VarInt_IsZigZagEncoded_LikeTheCSharpWriter', () {
    final ByteWriter w = ByteWriter();
    w.writeVarInt(-1);
    w.writeVarInt(1);
    w.writeVarInt(64);
    final Uint8List bytes = w.toArray();
    expect(bytes, [0x01, 0x02, 0x80, 0x01]);
  });

  test('GameTime_UsesA360DayYear', () {
    GameTime.useEra('1936');
    expect(GameTime.dateAt(0), const GameDate(1936, 1, 1, 0));
    expect(GameTime.dateAt(GameTime.ticksPerYear), const GameDate(1937, 1, 1, 0));
    expect(GameTime.dateAt(23).hour, 23);
    expect(GameTime.tickAt(1936, 1, 1, 0), 0);
    expect(GameTime.formatIso(const GameDate(1936, 3, 5, 7)), '1936-03-05T07:00');
    expect(const GameDate(1936, 1, 2, 0).tick, GameTime.ticksPerDay);
  });
}
