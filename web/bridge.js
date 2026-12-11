/* The one seam between the page and the simulation.
   On the phone, window.GSAndroid is the C# javascript bridge and every call crosses into the real simulation.
   In the browser harness there is no bridge, so the same calls replay payloads the fixture dump recorded from
   the real simulation: identical shapes, real numbers, no hand-written state. */
(function (global) {
  'use strict';

  var params = new URLSearchParams(global.location.search);
  var fixtureDir = params.get('fixtures') || 'fixtures-2026';
  var cache = {};

  function loadJson(name) {
    if (!cache[name]) {
      cache[name] = fetch(fixtureDir + '/' + name + '.json').then(function (response) {
        if (!response.ok) throw new Error('missing fixture ' + name);
        return response.json();
      });
    }
    return cache[name];
  }

  function loadText(name) {
    if (!cache[name]) {
      cache[name] = fetch(fixtureDir + '/' + name).then(function (response) {
        if (!response.ok) throw new Error('missing fixture ' + name);
        return response.text();
      });
    }
    return cache[name];
  }

  var stateCache = null;

  function withState(extra) {
    return loadJson('state').then(function (payload) {
      stateCache = payload;
      var merged = JSON.parse(JSON.stringify(payload));
      if (extra) for (var key in extra) merged[key] = extra[key];
      return merged;
    });
  }

  function stubCall(method, args) {
    method = (method || '').toLowerCase();
    args = args || {};
    switch (method) {
      case 'map': return loadText('map.b64').then(function (base64) {
        return { ok: true, kind: 'map', era: '2026', base64: base64 };
      });
      case 'boot': return loadJson('boot');
      case 'newgame':
        if (params.get('sel') === '1') return loadJson('state-selected');
        if (params.get('demand') === '1') return loadJson('state-demanded');
        if (params.get('demand') === '1') return loadJson('state-demanded');
        if (params.get('peace') === '1') return loadJson('state-peace');
        if (params.get('cheats') === '1') return loadJson('state-cheats');
        return loadJson('newgame');
      case 'state':
        if (params.get('armed') === '1') return loadJson('state-armed');
        if (params.get('sel') === '1') return loadJson('state-selected');
        return loadJson('state');
      case 'tick': return loadJson('state');
      case 'resume': return withState({});
      case 'pause': return withState({});
      case 'speed': return loadJson('state');
      case 'selectset': return withState({});
      case 'alliancescreen': return loadJson('alliancescreen');
      case 'invite': return withState({ message: 'الطلب اتبعت.' });
      case 'aid': return withState({ message: 'المساعدة وصلت.' });
      case 'selectprovince': {
        // ?panel=batch replays the panel the engine dumped while two provinces were picked, so the batch order
        // can be rendered from real numbers. It is only served for the province that panel was taken on.
        if (params.get('panel') === 'batch') {
          return loadJson('province-batch').then(function (payload) {
            if (!payload || !payload.panel || payload.panel.province !== args.id) throw new Error('not the batch panel');
            return payload;
          }).catch(function () { return loadJson('province-own'); });
        }
        var wanted = 'province-own';
        if (args.id === 1) wanted = 'province-other';
        return loadJson(wanted).catch(function () { return loadJson('province-other'); });
      }
      case 'selectarmy':
        if (params.get('armed') === '1') {
          return loadJson('army-armed').catch(function () { return { ok: false, error: 'stub' }; });
        }
        return Promise.resolve({ ok: false, error: 'stub' });
      case 'why': return loadJson('why');
      case 'catchup': return loadJson('catchup');
      case 'book': return loadJson('book');
      case 'score': return loadJson('score');
      case 'memory': return loadJson('memory');
      case 'diplomacy':
        return params.get('vassal') === '1' ? loadJson('diplomacy-vassal') : loadJson('diplomacy');
      case 'log': return loadJson('log');
      case 'save': return Promise.resolve({ ok: true, kind: 'save', message: 'الحملة اتحفظت', bytes: 0 });
      case 'load': return loadJson('state');
      default: return withState({ accepted: true, message: '' });
    }
  }

  var GS = {
    isNative: !!global.GSAndroid,
    call: function (method, args) {
      // harness mode: a bridge that answers null and throws, to prove the page still says something readable
      if (params.get('stub') === 'broken') {
        if (method === 'map' || method === 'boot' || method === 'newgame') {
          return Promise.reject(new Error('stub: bridge returned null'));
        }
        return Promise.resolve(null);
      }
      if (GS.isNative) {
        // A null back from the interface, or an interface that is not there at all, is a rejection here so the
        // page can show it instead of dying on a bare throw.
        try {
          var raw = global.GSAndroid.call(method, JSON.stringify(args || {}));
          if (raw === null || raw === undefined) throw new Error('bridge returned null');
          return Promise.resolve(JSON.parse(raw));
        } catch (error) {
          return Promise.reject(error);
        }
      }
      return stubCall(method, args);
    },
    // No image files: a flag is drawn here as an SVG data URI from the nation's own map colour. Two bands in
    // that colour and a darker shade, and the tag written on it, so every nation is told apart at a glance and
    // nothing raster ever enters the package.
    flagUrl: function (tag) {
      if (!tag) return 'data:image/svg+xml;utf8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 60 40"></svg>');
      var code = String(tag).toUpperCase();
      var base = '#7d8a86';
      var lists = global.GS_NATIONS || {};
      for (var era in lists) {
        if (!lists.hasOwnProperty(era)) continue;
        var nations = (lists[era] && lists[era].nations) || [];
        for (var i = 0; i < nations.length; i++) {
          if (nations[i].tag === code) { base = nations[i].color || base; break; }
        }
      }
      var shade = shadeOf(base, -0.35);
      var svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 60 40">' +
        '<rect width="60" height="40" rx="4" fill="' + base + '"/>' +
        '<rect y="26" width="60" height="14" fill="' + shade + '"/>' +
        '<rect x="0" y="0" width="6" height="40" fill="' + shade + '"/>' +
        '<text x="33" y="26" font-family="Cairo, sans-serif" font-size="15" font-weight="700" ' +
        'text-anchor="middle" fill="#1b1f22">' + code + '</text></svg>';
      return 'data:image/svg+xml;utf8,' + encodeURIComponent(svg);
    },
    era: function () { return '2026'; }
  };

  function shadeOf(hex, amount) {
    var m = /^#([0-9a-f]{6})$/i.exec(hex || '');
    if (!m) return hex;
    var value = parseInt(m[1], 16);
    var r = (value >> 16) & 255, g = (value >> 8) & 255, b = value & 255;
    var adjust = function (channel) {
      var next = amount < 0 ? channel * (1 + amount) : channel + (255 - channel) * amount;
      return Math.max(0, Math.min(255, Math.round(next)));
    };
    var out = (adjust(r) << 16) | (adjust(g) << 8) | adjust(b);
    return '#' + ('000000' + out.toString(16)).slice(-6);
  }

  global.GS = GS;
})(window);
