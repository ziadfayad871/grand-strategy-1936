import 'dart:convert';
import 'dart:typed_data';

/// Little-endian, explicit byte layout. Port of ByteWriter / ByteReader in
/// src/GrandStrategy.Sim/Serialization/ByteWriter.cs. Every command, event
/// and save goes through this so the bytes on the device and on the server
/// are identical.
class ByteWriter {
  Uint8List _buffer;
  int _length = 0;

  ByteWriter([int capacity = 256]) : _buffer = Uint8List(capacity < 16 ? 16 : capacity);

  int get length => _length;

  void _ensure(int extra) {
    if (_length + extra <= _buffer.length) return;
    int size = _buffer.length * 2;
    while (size < _length + extra) {
      size *= 2;
    }
    final Uint8List next = Uint8List(size);
    next.setRange(0, _length, _buffer);
    _buffer = next;
  }

  void writeByte(int value) {
    _ensure(1);
    _buffer[_length++] = value & 0xFF;
  }

  void writeBool(bool value) => writeByte(value ? 1 : 0);

  void writeUInt16(int value) {
    _ensure(2);
    _buffer[_length++] = value & 0xFF;
    _buffer[_length++] = (value >> 8) & 0xFF;
  }

  void writeInt32(int value) {
    _ensure(4);
    _buffer[_length++] = value & 0xFF;
    _buffer[_length++] = (value >> 8) & 0xFF;
    _buffer[_length++] = (value >> 16) & 0xFF;
    _buffer[_length++] = (value >> 24) & 0xFF;
  }

  void writeUInt32(int value) => writeInt32(value);

  void writeInt64(int value) {
    writeInt32(value & 0xFFFFFFFF);
    writeInt32(value >> 32);
  }

  void writeUInt64(int value) => writeInt64(value);

  void writeDouble(double value) {
    final ByteData data = ByteData(8)..setFloat64(0, value, Endian.little);
    writeRaw(data.buffer.asUint8List());
  }

  void writeSingle(double value) {
    final ByteData data = ByteData(4)..setFloat32(0, value, Endian.little);
    writeRaw(data.buffer.asUint8List());
  }

  /// Zig-zag varint: small magnitudes cost one byte.
  void writeVarInt(int value) {
    final int zig = ((value << 1) ^ (value >> 31)) & 0xFFFFFFFF;
    writeVarUInt(zig);
  }

  void writeVarUInt(int value) {
    int v = value & 0xFFFFFFFF;
    while (v >= 0x80) {
      writeByte((v & 0x7F) | 0x80);
      v >>= 7;
    }
    writeByte(v);
  }

  void writeString(String? value) {
    if (value == null) {
      writeVarUInt(0xFFFFFFFF);
      return;
    }
    final List<int> bytes = utf8.encode(value);
    writeVarUInt(bytes.length);
    writeRaw(bytes);
  }

  void writeRaw(List<int> source, [int offset = 0, int? count]) {
    final int n = count ?? source.length - offset;
    _ensure(n);
    _buffer.setRange(_length, _length + n, source, offset);
    _length += n;
  }

  Uint8List toArray() {
    final Uint8List result = Uint8List(_length);
    result.setRange(0, _length, _buffer);
    return result;
  }
}

class ByteReader {
  final Uint8List _data;
  int _position = 0;

  ByteReader(this._data);

  int get position => _position;
  int get remaining => _data.length - _position;
  bool get atEnd => _position >= _data.length;

  void _need(int count) {
    if (_position + count > _data.length) {
      throw StateError('Read past end of buffer at $_position ($count needed, $remaining left).');
    }
  }

  int readByte() {
    _need(1);
    return _data[_position++];
  }

  bool readBool() => readByte() != 0;

  int readUInt16() {
    _need(2);
    final int value = _data[_position] | (_data[_position + 1] << 8);
    _position += 2;
    return value;
  }

  int readInt32() {
    _need(4);
    int value = _data[_position] |
        (_data[_position + 1] << 8) |
        (_data[_position + 2] << 16) |
        (_data[_position + 3] << 24);
    _position += 4;
    // C# int is signed 32-bit; Dart ints are 64-bit, so sign-extend explicitly.
    if ((value & 0x80000000) != 0) value -= 0x100000000;
    return value;
  }

  int readUInt32() => readInt32();

  int readInt64() {
    final int low = readInt32() & 0xFFFFFFFF;
    final int high = readInt32();
    return low | (high << 32);
  }

  int readUInt64() => readInt64();

  double readDouble() {
    final Uint8List bytes = readRaw(8);
    return ByteData.sublistView(bytes).getFloat64(0, Endian.little);
  }

  double readSingle() {
    final Uint8List bytes = readRaw(4);
    return ByteData.sublistView(bytes).getFloat32(0, Endian.little);
  }

  int readVarUInt() {
    int result = 0;
    int shift = 0;
    while (true) {
      final int b = readByte();
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) break;
      shift += 7;
      if (shift > 35) throw StateError('Varint too long at $_position.');
    }
    return result & 0xFFFFFFFF;
  }

  int readVarInt() {
    final int zig = readVarUInt();
    return (zig >> 1) ^ -(zig & 1);
  }

  String? readString() {
    final int length = readVarUInt();
    if (length == 0xFFFFFFFF) return null;
    if (length > remaining) throw StateError('String length $length exceeds buffer.');
    final String value = utf8.decode(_data.sublist(_position, _position + length));
    _position += length;
    return value;
  }

  Uint8List readRaw(int count) {
    _need(count);
    final Uint8List result = Uint8List.fromList(_data.sublist(_position, _position + count));
    _position += count;
    return result;
  }
}
