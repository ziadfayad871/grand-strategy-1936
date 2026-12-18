import 'dart:typed_data';

import '../core/hashing.dart';
import '../serialization/byte_io.dart';
import 'province_definition.dart';
import 'province_map.dart';

/// GSPM binary province map. Port of src/GrandStrategy.Sim/Map/MapFormat.cs.
///
/// Layout:
///   magic "GSPM" | u16 version | u16 flags | string era
///   i32 nationCount | i32 provinceCount | 4 x i32 bounds (fixed 1e-5 degrees)
///   nations:  string tag, string name, string nameArabic, r, g, b, varint capital
///   provinces: byte nation, string adm1, string name, byte flags, 6 x i32 (centre + bbox),
///              varuint ringCount, per ring: varuint points, i32 first x/y, then varint deltas
///   adjacency: per province varuint degree then varuint neighbour ids
///   u64 FNV-1a checksum of everything above
class MapFormat {
  static const int coordinateScale = 100000;
  static const List<int> _magic = [0x47, 0x53, 0x50, 0x4D]; // GSPM

  static ProvinceMap read(Uint8List data) {
    if (data.length < 24) throw StateError('map file is too small to be a map');
    if (data[0] != _magic[0] || data[1] != _magic[1] || data[2] != _magic[2] || data[3] != _magic[3]) {
      throw StateError('not a GSPM map file (bad magic)');
    }

    final Uint8List body = Uint8List.sublistView(data, 0, data.length - 8);
    // Checksum is stored little-endian; read the 8 bytes with the same integer arithmetic as C#.
    final ByteReader checksumReader = ByteReader(Uint8List.fromList(data.sublist(data.length -8)));
    final int expected = checksumReader.readUInt64();
    final int actual = Hashing.fnv1a64(body);
    if (expected != actual) {
      throw StateError('map file checksum mismatch: file is corrupt or was edited by hand');
    }

    final ByteReader r = ByteReader(data);
    r.readRaw(4);
    final int version = r.readUInt16();
    if (version < 1 || version > ProvinceMap.formatVersion) {
      throw StateError('unsupported map format version $version');
    }
    r.readUInt16();

    final ProvinceMap map = ProvinceMap();
    map.version = version;
    map.era = r.readString() ?? '';
    final int nationCount = r.readInt32();
    final int provinceCount = r.readInt32();
    map.minLon = _dequantize(r.readInt32());
    map.minLat = _dequantize(r.readInt32());
    map.maxLon = _dequantize(r.readInt32());
    map.maxLat = _dequantize(r.readInt32());
    map.checksum = actual;

    map.nations = List<NationDefinition>.generate(nationCount, (int i) {
      final NationDefinition n = NationDefinition();
      n.id = i;
      n.tag = r.readString() ?? '';
      n.name = r.readString() ?? '';
      n.nameArabic = r.readString() ?? '';
      n.red = r.readByte();
      n.green = r.readByte();
      n.blue = r.readByte();
      n.capitalProvince = r.readVarInt();
      return n;
    }, growable: false);

    map.provinces = List<ProvinceDefinition>.generate(provinceCount, (int i) {
      final ProvinceDefinition p = ProvinceDefinition();
      p.id = i;
      p.nationId = r.readByte();
      p.adm1Code = r.readString() ?? '';
      p.name = r.readString() ?? '';
      p.nameArabic = r.readString() ?? '';
      if (p.nameArabic.isEmpty) p.nameArabic = p.name;
      p.flags = r.readByte();
      if (version >= 3) {
        p.population = r.readVarInt();
        for (int slot = 0; slot < ReligionSlot.count; slot++) {
          p.religion[slot] = r.readByte();
        }
      }
      p.centerLon = _dequantize(r.readInt32());
      p.centerLat = _dequantize(r.readInt32());
      p.minLon = _dequantize(r.readInt32());
      p.minLat = _dequantize(r.readInt32());
      p.maxLon = _dequantize(r.readInt32());
      p.maxLat = _dequantize(r.readInt32());
      final int ringCount = r.readVarUInt();
      p.ringStart = Int32List(ringCount);
      p.ringLength = Int32List(ringCount);
      final List<double> points = <double>[];
      for (int ring = 0; ring < ringCount; ring++) {
        final int count = r.readVarUInt();
        p.ringStart[ring] = points.length ~/ 2;
        p.ringLength[ring] = count;
        if (count == 0) continue;
        int x = r.readInt32();
        int y = r.readInt32();
        points.add(_dequantize(x));
        points.add(_dequantize(y));
        for (int k = 1; k < count; k++) {
          x += r.readVarInt();
          y += r.readVarInt();
          points.add(_dequantize(x));
          points.add(_dequantize(y));
        }
      }
      p.points = Float32List.fromList(points);
      p.areaDeg2 = _computeArea(p);
      return p;
    }, growable: false);

    final Int32List start = Int32List(provinceCount + 1);
    final List<int> ids = <int>[];
    for (int i = 0; i < provinceCount; i++) {
      start[i] = ids.length;
      final int degree = r.readVarUInt();
      for (int k = 0; k < degree; k++) {
        ids.add(r.readVarUInt());
      }
    }
    start[provinceCount] = ids.length;
    map.buildIndexes(start, Int32List.fromList(ids));
    return map;
  }

  static double _computeArea(ProvinceDefinition p) {
    double total = 0;
    for (int r = 0; r < p.ringStart.length; r++) {
      final int s = p.ringStart[r] * 2;
      final int n = p.ringLength[r];
      if (n < 3) continue;
      double sum = 0;
      for (int i = 0, j = n - 1; i < n; j = i++) {
        final double xi = p.points[s + i * 2];
        final double yi = p.points[s + i * 2 + 1];
        final double xj = p.points[s + j * 2];
        final double yj = p.points[s + j * 2 + 1];
        sum += (xj * yi) - (xi * yj);
      }
      total += sum.abs() * 0.5;
    }
    return total;
  }

  // Dart's double -> int conversion truncates; C#'s Math.Round uses banker's
  // rounding. Use the same half-to-even rule so quantized values match.
  static int _quantize(double degrees) {
    final double scaled = degrees * coordinateScale;
    final double floor = scaled.floorToDouble();
    final double diff = scaled - floor;
    if (diff > 0.5) return floor.toInt() + 1;
    if (diff < 0.5) return floor.toInt();
    return (floor.toInt().isEven) ? floor.toInt() : floor.toInt() + 1;
  }

  static double _dequantize(int value) => value / coordinateScale;

  /// Writes a map in the same format (used by tests and tooling).
  static Uint8List write(ProvinceMap map) {
    final ByteWriter w = ByteWriter(4 * 1024 * 1024);
    w.writeRaw(_magic);
    w.writeUInt16(map.version);
    w.writeUInt16(0);
    w.writeString(map.era);
    w.writeInt32(map.nations.length);
    w.writeInt32(map.provinces.length);
    w.writeInt32(_quantize(map.minLon));
    w.writeInt32(_quantize(map.minLat));
    w.writeInt32(_quantize(map.maxLon));
    w.writeInt32(_quantize(map.maxLat));
    for (final NationDefinition n in map.nations) {
      w.writeString(n.tag);
      w.writeString(n.name);
      w.writeString(n.nameArabic);
      w.writeByte(n.red);
      w.writeByte(n.green);
      w.writeByte(n.blue);
      w.writeVarInt(n.capitalProvince);
    }
    for (final ProvinceDefinition p in map.provinces) {
      w.writeByte(p.nationId);
      w.writeString(p.adm1Code);
      w.writeString(p.name);
      w.writeString(p.nameArabic);
      w.writeByte(p.flags);
      w.writeVarInt(p.population);
      for (int slot = 0; slot < ReligionSlot.count; slot++) {
        w.writeByte(p.religion[slot]);
      }
      w.writeInt32(_quantize(p.centerLon));
      w.writeInt32(_quantize(p.centerLat));
      w.writeInt32(_quantize(p.minLon));
      w.writeInt32(_quantize(p.minLat));
      w.writeInt32(_quantize(p.maxLon));
      w.writeInt32(_quantize(p.maxLat));
      w.writeVarUInt(p.ringStart.length);
      for (int ring = 0; ring < p.ringStart.length; ring++) {
        final int points = p.ringLength[ring];
        w.writeVarUInt(points);
        if (points == 0) continue;
        final int start = p.ringStart[ring] * 2;
        int prevX = _quantize(p.points[start]);
        int prevY = _quantize(p.points[start + 1]);
        w.writeInt32(prevX);
        w.writeInt32(prevY);
        for (int k = 1; k < points; k++) {
          final int x = _quantize(p.points[start + k * 2]);
          final int y = _quantize(p.points[start + k * 2 + 1]);
          w.writeVarInt(x - prevX);
          w.writeVarInt(y - prevY);
          prevX = x;
          prevY = y;
        }
      }
    }
    for (int i = 0; i < map.provinces.length; i++) {
      final int degree = map.neighborCount(i);
      w.writeVarUInt(degree);
      for (int k = 0; k < degree; k++) {
        w.writeVarUInt(map.neighborAt(i, k));
      }
    }
    final Uint8List body = w.toArray();
    final int checksum = Hashing.fnv1a64(body);
    final ByteWriter finalWriter = ByteWriter(body.length + 8);
    finalWriter.writeRaw(body);
    finalWriter.writeUInt64(checksum);
    return finalWriter.toArray();
  }
}
