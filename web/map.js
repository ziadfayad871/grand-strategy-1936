/* Parses the committed .gsmap binary in the page and draws it to a canvas.
   The same file the C# simulation loads, so the map on screen and the map the
   simulation reasons over cannot drift apart. */
(function (global) {
  'use strict';

  function base64ToBytes(base64) {
    var binary = atob(base64);
    var bytes = new Uint8Array(binary.length);
    for (var i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    return bytes;
  }

  function Reader(bytes) {
    this.bytes = bytes;
    this.view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    this.pos = 0;
  }
  Reader.prototype.u8 = function () { return this.bytes[this.pos++]; };
  Reader.prototype.u16 = function () { var v = this.view.getUint16(this.pos, true); this.pos += 2; return v; };
  Reader.prototype.i32 = function () { var v = this.view.getInt32(this.pos, true); this.pos += 4; return v; };
  Reader.prototype.varuint = function () {
    var result = 0, shift = 0, b;
    do { b = this.bytes[this.pos++]; result += (b & 0x7f) * Math.pow(2, shift); shift += 7; } while (b & 0x80);
    return result;
  };
  Reader.prototype.varint = function () { var z = this.varuint(); return (z >>> 1) ^ -(z & 1); };
  Reader.prototype.str = function () {
    var length = this.varuint();
    if (length === 0xFFFFFFFF) return null;
    var out = '';
    var end = this.pos + length;
    while (this.pos < end) {
      var c = this.bytes[this.pos++];
      if (c < 0x80) out += String.fromCharCode(c);
      else if (c < 0xE0) out += String.fromCharCode(((c & 0x1F) << 6) | (this.bytes[this.pos++] & 0x3F));
      else if (c < 0xF0) out += String.fromCharCode(((c & 0x0F) << 12) | ((this.bytes[this.pos++] & 0x3F) << 6) | (this.bytes[this.pos++] & 0x3F));
      else {
        var cp = ((c & 0x07) << 18) | ((this.bytes[this.pos++] & 0x3F) << 12) | ((this.bytes[this.pos++] & 0x3F) << 6) | (this.bytes[this.pos++] & 0x3F);
        cp -= 0x10000;
        out += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
      }
    }
    return out;
  };

  var SCALE = 100000;

  function parse(bytes) {
    var r = new Reader(bytes);
    if (bytes[0] !== 71 || bytes[1] !== 83 || bytes[2] !== 80 || bytes[3] !== 77) throw new Error('not a GSPM map');
    r.pos = 4;
    r.u16(); r.u16();
    var map = { era: r.str(), nations: [], provinces: [] };
    var nationCount = r.i32(), provinceCount = r.i32();
    map.minLon = r.i32() / SCALE; map.minLat = r.i32() / SCALE;
    map.maxLon = r.i32() / SCALE; map.maxLat = r.i32() / SCALE;
    for (var i = 0; i < nationCount; i++) {
      map.nations.push({
        id: i, tag: r.str(), name: r.str(), nameArabic: r.str(),
        r: r.u8(), g: r.u8(), b: r.u8(), capital: r.varint()
      });
    }
    for (var p = 0; p < provinceCount; p++) {
      var province = {
        id: p, owner: r.u8(), code: r.str(), name: r.str(), nameArabic: r.str(), flags: r.u8(),
        cx: r.i32() / SCALE, cy: r.i32() / SCALE,
        minLon: r.i32() / SCALE, minLat: r.i32() / SCALE, maxLon: r.i32() / SCALE, maxLat: r.i32() / SCALE,
        rings: []
      };
      var ringCount = r.varuint();
      for (var k = 0; k < ringCount; k++) {
        var points = r.varuint();
        var ring = new Float32Array(points * 2);
        if (points > 0) {
          var x = r.i32(), y = r.i32();
          ring[0] = x / SCALE; ring[1] = y / SCALE;
          for (var q = 1; q < points; q++) {
            x += r.varint(); y += r.varint();
            ring[q * 2] = x / SCALE; ring[q * 2 + 1] = y / SCALE;
          }
        }
        province.rings.push(ring);
      }
      map.provinces.push(province);
    }
    return map;
  }

  function MapRenderer(map) {
    this.map = map;
    this.nationColor = [];
    for (var i = 0; i < map.nations.length; i++) {
      var n = map.nations[i];
      this.nationColor.push('rgb(' + n.r + ',' + n.g + ',' + n.b + ')');
    }
    this.width = 2048;
    this.height = 1024;
  }

  MapRenderer.prototype.project = function (lon, lat, width, height) {
    var map = this.map;
    var x = (lon - map.minLon) / (map.maxLon - map.minLon) * width;
    var y = (map.maxLat - lat) / (map.maxLat - map.minLat) * height;
    return [x, y];
  };

  MapRenderer.prototype.path = function (ctx, province, width, height) {
    ctx.beginPath();
    for (var k = 0; k < province.rings.length; k++) {
      var ring = province.rings[k];
      for (var q = 0; q < ring.length; q += 2) {
        var point = this.project(ring[q], ring[q + 1], width, height);
        if (q === 0) ctx.moveTo(point[0], point[1]); else ctx.lineTo(point[0], point[1]);
      }
      ctx.closePath();
    }
  };

  /* Ownership comes from the simulation each tick; geometry is fixed, so this is a repaint, not a reload. */
  /* Repaints only what changed. A tick usually moves one or two provinces; rebuilding all 4,500 polygons for that
     is what made the phone stutter while the clock ran. */
  MapRenderer.prototype.buildOwners = function (owners, controllers, selectedId) {
    var canvas = this.base || (this.base = document.createElement('canvas'));
    var resized = canvas.width !== this.width || canvas.height !== this.height;
    if (resized) { canvas.width = this.width; canvas.height = this.height; }
    var ctx = canvas.getContext('2d');
    var map = this.map;
    var count = map.provinces.length;
    var full = resized || !this.lastOwners || this.lastOwners.length !== count;

    if (full) {
      ctx.fillStyle = '#C6D6D5';
      ctx.fillRect(0, 0, canvas.width, canvas.height);
      this.lastOwners = new Uint8Array(count);
      this.lastControllers = new Uint8Array(count);
      this.lastSelected = -1;
    }

    for (var i = 0; i < count; i++) {
      var owner = owners ? owners[i] : map.provinces[i].owner;
      var controller = controllers ? controllers[i] : owner;
      if (!full &&
          this.lastOwners[i] === owner &&
          this.lastControllers[i] === controller &&
          i !== selectedId &&
          i !== this.lastSelected) continue;
      this.paintProvince(ctx, i, owner, controller, canvas.width, canvas.height);
      this.lastOwners[i] = owner;
      this.lastControllers[i] = controller;
    }

    if (selectedId != null && selectedId >= 0 && map.provinces[selectedId]) {
      this.path(ctx, map.provinces[selectedId], canvas.width, canvas.height);
      ctx.lineWidth = 4;
      ctx.strokeStyle = '#D9A33C';
      ctx.stroke();
    }
    this.lastSelected = selectedId == null ? -1 : selectedId;
    return canvas;
  };

  MapRenderer.prototype.paintProvince = function (ctx, index, owner, controller, width, height) {
    var province = this.map.provinces[index];
    this.path(ctx, province, width, height);
    ctx.fillStyle = owner === 0 ? '#EDE4CE' : this.nationColor[owner];
    ctx.fill();
    ctx.lineWidth = 0.6;
    ctx.strokeStyle = 'rgba(56,52,42,0.35)';
    ctx.stroke();
    if (controller !== owner) {
      ctx.save();
      ctx.globalAlpha = 0.35;
      ctx.fillStyle = this.nationColor[controller];
      ctx.fill();
      ctx.restore();
    }
  };

  MapRenderer.prototype.buildPicker = function () {
    var canvas = this.picker || (this.picker = document.createElement('canvas'));
    canvas.width = this.width; canvas.height = this.height;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = '#000000';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    var map = this.map;
    for (var i = 0; i < map.provinces.length; i++) {
      var province = map.provinces[i];
      var id = province.id + 1;
      this.path(ctx, province, canvas.width, canvas.height);
      ctx.fillStyle = 'rgb(' + (id & 255) + ',' + ((id >> 8) & 255) + ',' + ((id >> 16) & 255) + ')';
      ctx.fill();
    }
    return canvas;
  };

  MapRenderer.prototype.pick = function (worldX, worldY) {
    var canvas = this.picker || this.buildPicker();
    var ctx = canvas.getContext('2d');
    var x = Math.round(worldX), y = Math.round(worldY);
    if (x < 0 || y < 0 || x >= canvas.width || y >= canvas.height) return -1;
    var pixel = ctx.getImageData(x, y, 1, 1).data;
    var id = pixel[0] | (pixel[1] << 8) | (pixel[2] << 16);
    return id === 0 ? -1 : id - 1;
  };

  global.GSMap = {
    parse: parse,
    parseBase64: function (base64) { return parse(base64ToBytes(base64)); },
    MapRenderer: MapRenderer
  };
})(window);
