#!/usr/bin/env python3
"""Render a .gsmap province map to a PNG for inspection.

This is a development aid, not the game renderer: it exists so a human can look at the committed
data and see that the provinces are real and the 1936 nation colours line up. The game draws the
same data through Unity meshes.
"""
import struct, sys
from PIL import Image, ImageDraw

INK = (56, 52, 42)
SEA = (198, 214, 213)
PAPER = (246, 238, 220)


class Reader:
    def __init__(self, data):
        self.data = data
        self.pos = 0

    def byte(self):
        b = self.data[self.pos]
        self.pos += 1
        return b

    def u16(self):
        v = struct.unpack_from('<H', self.data, self.pos)[0]
        self.pos += 2
        return v

    def i32(self):
        v = struct.unpack_from('<i', self.data, self.pos)[0]
        self.pos += 4
        return v

    def varuint(self):
        result = 0
        shift = 0
        while True:
            b = self.byte()
            result |= (b & 0x7F) << shift
            if not b & 0x80:
                return result
            shift += 7

    def varint(self):
        z = self.varuint()
        return (z >> 1) ^ -(z & 1)

    def string(self):
        n = self.varuint()
        if n == 0xFFFFFFFF:
            return None
        s = self.data[self.pos:self.pos + n].decode('utf-8')
        self.pos += n
        return s


def load(path):
    data = open(path, 'rb').read()
    r = Reader(data)
    assert data[:4] == b'GSPM'
    r.pos = 4
    version = r.u16()
    r.u16()
    era = r.string()
    nations = r.i32()
    provinces = r.i32()
    bounds = [r.i32() / 1e5 for _ in range(4)]
    nation_list = []
    for _ in range(nations):
        tag = r.string()
        name = r.string()
        arabic = r.string()
        col = (r.byte(), r.byte(), r.byte())
        capital = r.varint()
        nation_list.append({'tag': tag, 'name': name, 'arabic': arabic, 'color': col, 'capital': capital})
    prov_list = []
    for i in range(provinces):
        nation = r.byte()
        adm1 = r.string()
        name = r.string()
        flags = r.byte()
        cx = r.i32() / 1e5
        cy = r.i32() / 1e5
        bbox = [r.i32() / 1e5 for _ in range(4)]
        rings = []
        for _ in range(r.varuint()):
            count = r.varuint()
            if count == 0:
                rings.append([])
                continue
            x = r.i32()
            y = r.i32()
            pts = [(x / 1e5, y / 1e5)]
            for _ in range(count - 1):
                x += r.varint()
                y += r.varint()
                pts.append((x / 1e5, y / 1e5))
            rings.append(pts)
        prov_list.append({'nation': nation, 'adm1': adm1, 'name': name, 'flags': flags,
                          'center': (cx, cy), 'bbox': bbox, 'rings': rings})
    return {'era': era, 'bounds': bounds, 'nations': nation_list, 'provinces': prov_list}


def render(map_data, out_path, width=2400, height=1200):
    img = Image.new('RGB', (width, height), SEA)
    draw = ImageDraw.Draw(img)

    def project(lon, lat):
        return ((lon + 180.0) / 360.0 * width, (90.0 - lat) / 180.0 * height)

    for prov in map_data['provinces']:
        color = tuple(map_data['nations'][prov['nation']]['color'])
        for ring in prov['rings']:
            if len(ring) < 3:
                continue
            draw.polygon([project(x, y) for x, y in ring], fill=color)

    for prov in map_data['provinces']:
        for ring in prov['rings']:
            if len(ring) < 3:
                continue
            draw.line([project(x, y) for x, y in ring], fill=INK, width=1)

    img.save(out_path)
    return img


if __name__ == '__main__':
    source = sys.argv[1] if len(sys.argv) > 1 else 'data/provinces/world-1936.gsmap'
    target = sys.argv[2] if len(sys.argv) > 2 else 'docs/design/preview-m1-world-map.png'
    data = load(source)
    print('era', data['era'], 'nations', len(data['nations']), 'provinces', len(data['provinces']))
    render(data, target)
    print('wrote', target)
