using System;
using System.Collections.Generic;
using System.Text;

namespace GrandStrategy.Sim.Serialization
{
    /// <summary>
    /// Little-endian, explicit byte layout. Every command, event and save goes through this so the bytes on the
    /// device and on the server are identical. No reflection, no JSON: the format cannot drift between runtimes.
    /// </summary>
    public sealed class ByteWriter
    {
        private byte[] _buffer;
        private int _length;

        public ByteWriter(int capacity = 256)
        {
            _buffer = new byte[capacity < 16 ? 16 : capacity];
            _length = 0;
        }

        public int Length { get { return _length; } }

        private void Ensure(int extra)
        {
            if (_length + extra <= _buffer.Length) return;
            int size = _buffer.Length * 2;
            while (size < _length + extra) size *= 2;
            Array.Resize(ref _buffer, size);
        }

        public void WriteByte(byte value)
        {
            Ensure(1);
            _buffer[_length++] = value;
        }

        public void WriteBool(bool value) { WriteByte(value ? (byte)1 : (byte)0); }

        public void WriteUInt16(ushort value)
        {
            Ensure(2);
            _buffer[_length++] = (byte)value;
            _buffer[_length++] = (byte)(value >> 8);
        }

        public void WriteInt32(int value)
        {
            Ensure(4);
            _buffer[_length++] = (byte)value;
            _buffer[_length++] = (byte)(value >> 8);
            _buffer[_length++] = (byte)(value >> 16);
            _buffer[_length++] = (byte)(value >> 24);
        }

        public void WriteUInt32(uint value) { WriteInt32(unchecked((int)value)); }

        public void WriteInt64(long value)
        {
            WriteInt32(unchecked((int)(value & 0xFFFFFFFF)));
            WriteInt32(unchecked((int)(value >> 32)));
        }

        public void WriteUInt64(ulong value) { WriteInt64(unchecked((long)value)); }

        public void WriteDouble(double value) { WriteInt64(BitConverter.DoubleToInt64Bits(value)); }

        public void WriteSingle(float value) { WriteInt32(BitConverter.ToInt32(BitConverter.GetBytes(value), 0)); }

        /// <summary>Zig-zag varint: small magnitudes cost one byte, which keeps 690k map points in the low megabytes.</summary>
        public void WriteVarInt(int value)
        {
            uint zig = (uint)((value << 1) ^ (value >> 31));
            WriteVarUInt(zig);
        }

        public void WriteVarUInt(uint value)
        {
            while (value >= 0x80)
            {
                WriteByte((byte)(value | 0x80));
                value >>= 7;
            }
            WriteByte((byte)value);
        }

        public void WriteString(string value)
        {
            if (value == null) { WriteVarUInt(0xFFFFFFFF); return; }
            byte[] bytes = Encoding.UTF8.GetBytes(value);
            WriteVarUInt((uint)bytes.Length);
            WriteRaw(bytes, 0, bytes.Length);
        }

        public void WriteRaw(byte[] source, int offset, int count)
        {
            Ensure(count);
            Buffer.BlockCopy(source, offset, _buffer, _length, count);
            _length += count;
        }

        public void WriteRaw(byte[] source) { WriteRaw(source, 0, source.Length); }

        public byte[] ToArray()
        {
            byte[] result = new byte[_length];
            Buffer.BlockCopy(_buffer, 0, result, 0, _length);
            return result;
        }
    }

    public sealed class ByteReader
    {
        private readonly byte[] _data;
        private int _position;

        public ByteReader(byte[] data) { _data = data; _position = 0; }

        public int Position { get { return _position; } }
        public int Remaining { get { return _data.Length - _position; } }
        public bool AtEnd { get { return _position >= _data.Length; } }

        private void Need(int count)
        {
            if (_position + count > _data.Length)
                throw new InvalidOperationException("Read past end of buffer at " + _position + " (" + count + " needed, " + Remaining + " left).");
        }

        public byte ReadByte() { Need(1); return _data[_position++]; }

        public bool ReadBool() { return ReadByte() != 0; }

        public ushort ReadUInt16()
        {
            Need(2);
            ushort value = (ushort)(_data[_position] | (_data[_position + 1] << 8));
            _position += 2;
            return value;
        }

        public int ReadInt32()
        {
            Need(4);
            int value = _data[_position] | (_data[_position + 1] << 8) | (_data[_position + 2] << 16) | (_data[_position + 3] << 24);
            _position += 4;
            return value;
        }

        public uint ReadUInt32() { return unchecked((uint)ReadInt32()); }

        public long ReadInt64()
        {
            long low = (uint)ReadInt32();
            long high = ReadInt32();
            return low | (high << 32);
        }

        public ulong ReadUInt64() { return unchecked((ulong)ReadInt64()); }

        public double ReadDouble() { return BitConverter.Int64BitsToDouble(ReadInt64()); }

        public float ReadSingle() { return BitConverter.ToSingle(BitConverter.GetBytes(ReadInt32()), 0); }

        public uint ReadVarUInt()
        {
            uint result = 0;
            int shift = 0;
            while (true)
            {
                byte b = ReadByte();
                result |= (uint)(b & 0x7F) << shift;
                if ((b & 0x80) == 0) break;
                shift += 7;
                if (shift > 35) throw new InvalidOperationException("Varint too long at " + _position + ".");
            }
            return result;
        }

        public int ReadVarInt()
        {
            uint zig = ReadVarUInt();
            return (int)(zig >> 1) ^ -(int)(zig & 1);
        }

        public string ReadString()
        {
            uint length = ReadVarUInt();
            if (length == 0xFFFFFFFF) return null;
            if (length > (uint)Remaining) throw new InvalidOperationException("String length " + length + " exceeds buffer.");
            string value = Encoding.UTF8.GetString(_data, _position, (int)length);
            _position += (int)length;
            return value;
        }

        public byte[] ReadRaw(int count)
        {
            Need(count);
            byte[] result = new byte[count];
            Buffer.BlockCopy(_data, _position, result, 0, count);
            _position += count;
            return result;
        }
    }
}
