using System;
using System.Collections.Generic;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Serialization;

namespace GrandStrategy.Sim.Map
{
    /// <summary>
    /// GSPM v1, the compact binary province map. Layout:
    ///   magic "GSPM" | u16 version | u16 flags | string era
    ///   i32 nationCount | i32 provinceCount | 4 x i32 bounds (fixed 1e-5 degrees)
    ///   nations:  string tag, string name, string nameArabic, r, g, b, varint capital
    ///   provinces: byte nation, string adm1, string name, byte flags, 6 x i32 (centre + bbox),
    ///              varuint ringCount, per ring: varuint points, i32 first x/y, then varint deltas
    ///   adjacency: per province varuint degree then varuint neighbour ids
    ///   u64 FNV-1a checksum of everything above
    /// Coordinates are quantized to 1e-5 degrees (about 1.1 m) and delta-encoded, which is what keeps
    /// roughly five thousand real provinces in a couple of megabytes instead of tens.
    /// </summary>
    public static class MapFormat
    {
        public const int CoordinateScale = 100000;
        private static readonly byte[] Magic = { (byte)'G', (byte)'S', (byte)'P', (byte)'M' };

        public static byte[] Write(MapBuilder builder)
        {
            if (builder.Provinces.Count == 0) throw new InvalidOperationException("cannot write an empty map");
            if (builder.Nations.Count == 0) throw new InvalidOperationException("cannot write a map with no nations");

            double minLon = double.MaxValue, minLat = double.MaxValue, maxLon = double.MinValue, maxLat = double.MinValue;
            for (int i = 0; i < builder.Provinces.Count; i++)
            {
                ProvinceDraft p = builder.Provinces[i];
                for (int r = 0; r < p.Rings.Count; r++)
                {
                    double[] ring = p.Rings[r];
                    for (int k = 0; k < ring.Length; k += 2)
                    {
                        if (ring[k] < minLon) minLon = ring[k];
                        if (ring[k] > maxLon) maxLon = ring[k];
                        if (ring[k + 1] < minLat) minLat = ring[k + 1];
                        if (ring[k + 1] > maxLat) maxLat = ring[k + 1];
                    }
                }
            }

            ByteWriter w = new ByteWriter(4 * 1024 * 1024);
            w.WriteRaw(Magic);
            w.WriteUInt16((ushort)ProvinceMap.FormatVersion);
            w.WriteUInt16(0);
            w.WriteString(builder.Era ?? "");
            w.WriteInt32(builder.Nations.Count);
            w.WriteInt32(builder.Provinces.Count);
            w.WriteInt32(Quantize(minLon));
            w.WriteInt32(Quantize(minLat));
            w.WriteInt32(Quantize(maxLon));
            w.WriteInt32(Quantize(maxLat));

            for (int i = 0; i < builder.Nations.Count; i++)
            {
                NationDefinition n = builder.Nations[i];
                w.WriteString(n.Tag);
                w.WriteString(n.Name);
                w.WriteString(n.NameArabic);
                w.WriteByte(n.Red); w.WriteByte(n.Green); w.WriteByte(n.Blue);
                w.WriteVarInt(n.CapitalProvince);
            }

            for (int i = 0; i < builder.Provinces.Count; i++)
            {
                ProvinceDraft p = builder.Provinces[i];
                w.WriteByte(p.NationId);
                w.WriteString(p.Adm1Code ?? "");
                w.WriteString(p.Name ?? "");
                w.WriteString(p.NameArabic ?? p.Name ?? "");
                w.WriteByte(p.Flags);
                w.WriteVarInt(p.Population);
                for (int slot = 0; slot < ReligionSlot.Count; slot++)
                    w.WriteByte(p.Religion != null && slot < p.Religion.Length ? p.Religion[slot] : (byte)0);
                double pMinLon = double.MaxValue, pMinLat = double.MaxValue, pMaxLon = double.MinValue, pMaxLat = double.MinValue;
                for (int r = 0; r < p.Rings.Count; r++)
                {
                    double[] ring = p.Rings[r];
                    for (int k = 0; k < ring.Length; k += 2)
                    {
                        if (ring[k] < pMinLon) pMinLon = ring[k];
                        if (ring[k] > pMaxLon) pMaxLon = ring[k];
                        if (ring[k + 1] < pMinLat) pMinLat = ring[k + 1];
                        if (ring[k + 1] > pMaxLat) pMaxLat = ring[k + 1];
                    }
                }
                if (pMinLon > pMaxLon) { pMinLon = p.CenterLon; pMaxLon = p.CenterLon; }
                if (pMinLat > pMaxLat) { pMinLat = p.CenterLat; pMaxLat = p.CenterLat; }
                w.WriteInt32(Quantize(p.CenterLon));
                w.WriteInt32(Quantize(p.CenterLat));
                w.WriteInt32(Quantize(pMinLon));
                w.WriteInt32(Quantize(pMinLat));
                w.WriteInt32(Quantize(pMaxLon));
                w.WriteInt32(Quantize(pMaxLat));
                w.WriteVarUInt((uint)p.Rings.Count);
                for (int r = 0; r < p.Rings.Count; r++)
                {
                    double[] ring = p.Rings[r];
                    int points = ring.Length / 2;
                    w.WriteVarUInt((uint)points);
                    if (points == 0) continue;
                    int prevX = Quantize(ring[0]);
                    int prevY = Quantize(ring[1]);
                    w.WriteInt32(prevX);
                    w.WriteInt32(prevY);
                    for (int k = 1; k < points; k++)
                    {
                        int x = Quantize(ring[k * 2]);
                        int y = Quantize(ring[k * 2 + 1]);
                        w.WriteVarInt(x - prevX);
                        w.WriteVarInt(y - prevY);
                        prevX = x; prevY = y;
                    }
                }
            }

            for (int i = 0; i < builder.Provinces.Count; i++)
            {
                int[] neighbours = builder.GetNeighbors(i);
                w.WriteVarUInt((uint)neighbours.Length);
                for (int k = 0; k < neighbours.Length; k++) w.WriteVarUInt((uint)neighbours[k]);
            }

            byte[] body = w.ToArray();
            ulong checksum = Hashing.Fnv1a64(body);
            ByteWriter final = new ByteWriter(body.Length + 8);
            final.WriteRaw(body);
            final.WriteUInt64(checksum);
            return final.ToArray();
        }

        public static ProvinceMap Read(byte[] data)
        {
            if (data == null || data.Length < 24) throw new InvalidOperationException("map file is too small to be a map");
            if (data[0] != Magic[0] || data[1] != Magic[1] || data[2] != Magic[2] || data[3] != Magic[3])
                throw new InvalidOperationException("not a GSPM map file (bad magic)");

            byte[] body = new byte[data.Length - 8];
            Buffer.BlockCopy(data, 0, body, 0, body.Length);
            ulong expected = BitConverter.ToUInt64(new byte[]
            {
                data[data.Length - 8], data[data.Length - 7], data[data.Length - 6], data[data.Length - 5],
                data[data.Length - 4], data[data.Length - 3], data[data.Length - 2], data[data.Length - 1]
            }, 0);
            ulong actual = Hashing.Fnv1a64(body);
            if (expected != actual)
                throw new InvalidOperationException("map file checksum mismatch: file is corrupt or was edited by hand");

            ByteReader r = new ByteReader(data);
            r.ReadRaw(4);
            int version = r.ReadUInt16();
            // older maps stay readable: the 1936 map predates the demography fields and simply has none, which the
            // simulation treats as "no source figure" rather than as zero people
            if (version < 1 || version > ProvinceMap.FormatVersion)
                throw new InvalidOperationException("unsupported map format version " + version);
            r.ReadUInt16();

            ProvinceMap map = new ProvinceMap();
            map.Era = r.ReadString();
            int nationCount = r.ReadInt32();
            int provinceCount = r.ReadInt32();
            map.MinLon = Dequantize(r.ReadInt32());
            map.MinLat = Dequantize(r.ReadInt32());
            map.MaxLon = Dequantize(r.ReadInt32());
            map.MaxLat = Dequantize(r.ReadInt32());
            map.Checksum = actual;

            map.Nations = new NationDefinition[nationCount];
            for (int i = 0; i < nationCount; i++)
            {
                NationDefinition n = new NationDefinition();
                n.Id = (byte)i;
                n.Tag = r.ReadString();
                n.Name = r.ReadString();
                n.NameArabic = r.ReadString();
                n.Red = r.ReadByte();
                n.Green = r.ReadByte();
                n.Blue = r.ReadByte();
                n.CapitalProvince = r.ReadVarInt();
                map.Nations[i] = n;
            }

            map.Provinces = new ProvinceDefinition[provinceCount];
            for (int i = 0; i < provinceCount; i++)
            {
                ProvinceDefinition p = new ProvinceDefinition();
                p.Id = i;
                p.NationId = r.ReadByte();
                p.Adm1Code = r.ReadString();
                p.Name = r.ReadString();
                p.NameArabic = r.ReadString();
                if (string.IsNullOrEmpty(p.NameArabic)) p.NameArabic = p.Name;
                p.Flags = r.ReadByte();
                if (version >= 3)
                {
                    p.Population = r.ReadVarInt();
                    for (int slot = 0; slot < ReligionSlot.Count; slot++) p.Religion[slot] = r.ReadByte();
                }
                p.CenterLon = Dequantize(r.ReadInt32());
                p.CenterLat = Dequantize(r.ReadInt32());
                p.MinLon = Dequantize(r.ReadInt32());
                p.MinLat = Dequantize(r.ReadInt32());
                p.MaxLon = Dequantize(r.ReadInt32());
                p.MaxLat = Dequantize(r.ReadInt32());
                int ringCount = (int)r.ReadVarUInt();
                p.RingStart = new int[ringCount];
                p.RingLength = new int[ringCount];
                List<float> points = new List<float>(64);
                for (int ring = 0; ring < ringCount; ring++)
                {
                    int count = (int)r.ReadVarUInt();
                    p.RingStart[ring] = points.Count / 2;
                    p.RingLength[ring] = count;
                    if (count == 0) continue;
                    int x = r.ReadInt32();
                    int y = r.ReadInt32();
                    points.Add(Dequantize(x));
                    points.Add(Dequantize(y));
                    for (int k = 1; k < count; k++)
                    {
                        x += r.ReadVarInt();
                        y += r.ReadVarInt();
                        points.Add(Dequantize(x));
                        points.Add(Dequantize(y));
                    }
                }
                p.Points = points.ToArray();
                p.AreaDeg2 = ComputeArea(p);
                map.Provinces[i] = p;
            }

            int[] start = new int[provinceCount + 1];
            List<int> ids = new List<int>(provinceCount * 4);
            for (int i = 0; i < provinceCount; i++)
            {
                start[i] = ids.Count;
                int degree = (int)r.ReadVarUInt();
                for (int k = 0; k < degree; k++) ids.Add((int)r.ReadVarUInt());
            }
            start[provinceCount] = ids.Count;
            map.BuildIndexes(start, ids.ToArray());
            return map;
        }

        private static double ComputeArea(ProvinceDefinition p)
        {
            double total = 0;
            for (int r = 0; r < p.RingStart.Length; r++)
            {
                int s = p.RingStart[r] * 2;
                int n = p.RingLength[r];
                if (n < 3) continue;
                double sum = 0;
                for (int i = 0, j = n - 1; i < n; j = i++)
                {
                    double xi = p.Points[s + i * 2], yi = p.Points[s + i * 2 + 1];
                    double xj = p.Points[s + j * 2], yj = p.Points[s + j * 2 + 1];
                    sum += (xj * yi) - (xi * yj);
                }
                total += Math.Abs(sum) * 0.5;
            }
            return total;
        }

        private static int Quantize(double degrees) { return (int)Math.Round(degrees * CoordinateScale); }

        private static float Dequantize(int value) { return (float)(value / (double)CoordinateScale); }
    }
}
