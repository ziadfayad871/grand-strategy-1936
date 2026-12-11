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
    this.width = 2048;
    this.height = 1024;
    this.buildPalette();
  }

  function hslToRgb(h, s, l) {
    h = ((h % 360) + 360) % 360 / 360;
    var q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    var p = 2 * l - q;
    function channel(t) {
      if (t < 0) t += 1;
      if (t > 1) t -= 1;
      if (t < 1 / 6) return p + (q - p) * 6 * t;
      if (t < 1 / 2) return q;
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
      return p;
    }
    return [Math.round(channel(h + 1 / 3) * 255), Math.round(channel(h) * 255), Math.round(channel(h - 1 / 3) * 255)];
  }

  /* Every nation gets its own colour, derived from its id so it looks the same in every session, and no two
     nations that share a border get colours the eye confuses. Neighbours are found from the province bounding
     boxes in a coarse grid, which is cheap enough to do once when the map loads. */
  MapRenderer.prototype.buildPalette = function () {
    var map = this.map;
    var nations = map.nations;
    var provinces = map.provinces;
    var COLUMNS = 96, ROWS = 48;
    var spanLon = Math.max(1e-6, map.maxLon - map.minLon);
    var spanLat = Math.max(1e-6, map.maxLat - map.minLat);
    var cells = new Array(COLUMNS * ROWS);
    var i, j;

    function cellOf(province) {
      var lon = (province.minLon + province.maxLon) / 2;
      var lat = (province.minLat + province.maxLat) / 2;
      var column = Math.min(COLUMNS - 1, Math.max(0, Math.floor((lon - map.minLon) / spanLon * COLUMNS)));
      var row = Math.min(ROWS - 1, Math.max(0, Math.floor((lat - map.minLat) / spanLat * ROWS)));
      return row * COLUMNS + column;
    }

    for (i = 0; i < provinces.length; i++) {
      var cell = cellOf(provinces[i]);
      (cells[cell] || (cells[cell] = [])).push(i);
    }

    var neighbours = [];
    for (i = 0; i < nations.length; i++) neighbours.push(null);

    function touches(a, b) {
      var pad = 0.08;
      return a.minLon - pad <= b.maxLon && b.minLon - pad <= a.maxLon &&
             a.minLat - pad <= b.maxLat && b.minLat - pad <= a.maxLat;
    }

    for (i = 0; i < provinces.length; i++) {
      var province = provinces[i];
      if (!province.owner) continue;
      var base = cellOf(province);
      var row = Math.floor(base / COLUMNS), column = base % COLUMNS;
      for (var dr = -1; dr <= 1; dr++) {
        for (var dc = -1; dc <= 1; dc++) {
          var r = row + dr, c = column + dc;
          if (r < 0 || c < 0 || r >= ROWS || c >= COLUMNS) continue;
          var bucket = cells[r * COLUMNS + c];
          if (!bucket) continue;
          for (j = 0; j < bucket.length; j++) {
            var other = provinces[bucket[j]];
            if (!other.owner || other.owner === province.owner) continue;
            if (!touches(province, other)) continue;
            (neighbours[province.owner] || (neighbours[province.owner] = {}))[other.owner] = true;
          }
        }
      }
    }

    var hue = new Float64Array(nations.length);
    var assigned = new Uint8Array(nations.length);
    // muted enough to sit under the warm parchment palette, distinct enough to tell neighbours apart
    var saturation = 0.30, lightness = 0.63;
    for (i = 0; i < nations.length; i++) {
      var preferred = (i * 137.508) % 360;
      var chosen = preferred;
      for (var attempt = 0; attempt < 40; attempt++) {
        var candidate = (preferred + attempt * 17) % 360;
        var clash = false;
        var against = neighbours[i];
        if (against) {
          for (var other in against) {
            if (!against.hasOwnProperty(other)) continue;
            var otherId = Number(other);
            if (!assigned[otherId]) continue;
            var delta = Math.abs(((candidate - hue[otherId] + 540) % 360) - 180);
            if (delta > 180 - 26) { clash = true; break; }
          }
        }
        if (!clash) { chosen = candidate; break; }
      }
      hue[i] = chosen;
      assigned[i] = 1;
      var rgb = hslToRgb(chosen, saturation, lightness);
      this.nationColor.push('rgb(' + rgb[0] + ',' + rgb[1] + ',' + rgb[2] + ')');
    }
  };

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


  /* Strategic waterways: thin water channels that are not coastlines, drawn as part of the map pass. */
  MapRenderer.Canals = [
    { name: "قناة السويس", points: [[32.30, 31.26], [32.32, 30.85], [32.55, 30.32], [32.56, 29.97]] },
    { name: "مضيق البوسفور", points: [[29.05, 41.20], [29.10, 41.00], [29.03, 40.85]] },
    { name: "مضيق جبل طارق", points: [[-5.60, 35.95], [-5.35, 36.10], [-5.10, 36.20]] },
    { name: "مضيق هرمز", points: [[56.30, 26.70], [56.60, 26.55], [56.90, 26.40]] },
    { name: "باب المندب", points: [[43.30, 12.60], [43.55, 12.30], [43.80, 12.00]] },
    { name: "قناة بنما", points: [[-79.90, 9.35], [-79.60, 9.15], [-79.30, 8.95]] },
    { name: "المضائق الدنماركية", points: [[12.60, 56.10], [12.90, 55.60], [12.70, 55.20]] }
  ];

  MapRenderer.prototype.drawCanals = function (ctx, scale) {
    var map = this.map;
    var width = this.width, height = this.height;
    var canals = MapRenderer.Canals;
    ctx.save();
    ctx.strokeStyle = '#9FBDC0';
    ctx.lineCap = 'round';
    for (var c = 0; c < canals.length; c++) {
      var points = canals[c].points;
      ctx.beginPath();
      for (var i = 0; i < points.length; i++) {
        var point = this.project(points[i][0], points[i][1], width, height);
        if (i === 0) ctx.moveTo(point[0], point[1]); else ctx.lineTo(point[0], point[1]);
      }
      // thin at world scale, a real channel at the zoom a player uses on one region
      ctx.lineWidth = Math.max(0.8, Math.min(6, 1.6 / Math.max(0.08, scale)));
      ctx.stroke();
    }
    ctx.restore();
  };

  /* Army tokens. Drawn in screen space, so a badge keeps its size however far the map is zoomed: at world
     view one badge per province, zoomed in the same badge over the province the army stands in. */
  MapRenderer.prototype.drawArmies = function (ctx, armies, screenOf, scale) {
    if (!armies || !armies.length) return;
    var map = this.map;
    var size = scale > 1.6 ? 1 : 0.8;
    for (var i = 0; i < armies.length; i++) {
      var army = armies[i];
      var province = map.provinces[army.province];
      if (!province) continue;
      var from = screenOf(province.cx, province.cy);
      var x = from[0], y = from[1];
      var target = army.moveTarget >= 0 ? map.provinces[army.moveTarget] : null;
      if (target) {
        var to = screenOf(target.cx, target.cy);
        var t = Math.min(1, Math.max(0, (army.progress || 0) / 100));
        x = from[0] + (to[0] - from[0]) * t;
        y = from[1] + (to[1] - from[1]) * t;
      }
      var r = (6 + Math.sqrt(Math.max(1, army.strength)) * 1.1) * size;
      ctx.save();
      ctx.beginPath();
      ctx.arc(x, y, r, 0, Math.PI * 2);
      ctx.fillStyle = '#F6EEDC';
      ctx.fill();
      ctx.lineWidth = 1.8;
      ctx.strokeStyle = army.mine ? '#D9A33C' : 'rgba(56,52,42,.6)';
      ctx.stroke();
      ctx.fillStyle = army.mine ? '#38342A' : 'rgba(56,52,42,.75)';
      if (army.strength >= 12) {
        ctx.fillRect(x - r * 0.45, y - r * 0.12, r * 0.9, r * 0.3);
        ctx.fillRect(x - r * 0.12, y - r * 0.4, r * 0.45, r * 0.26);
      } else {
        ctx.beginPath();
        ctx.arc(x, y - r * 0.22, r * 0.19, 0, Math.PI * 2);
        ctx.fill();
        ctx.fillRect(x - r * 0.26, y + r * 0.02, r * 0.52, r * 0.4);
      }
      if (target) {
        ctx.beginPath();
        ctx.moveTo(x + r * 0.55, y - r * 0.6);
        ctx.lineTo(x + r * 1.15, y - r * 0.6);
        ctx.lineTo(x + r * 0.85, y - r * 1.0);
        ctx.closePath();
        ctx.fill();
      }
      ctx.restore();
    }
  };

  global.GSMap = {
    parse: parse,
    parseBase64: function (base64) { return parse(base64ToBytes(base64)); },
    MapRenderer: MapRenderer
  };
})(window);