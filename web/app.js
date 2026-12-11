/* Presentation and input only: every number here came from the simulation through the bridge. */
(function (global) {
  'use strict';

  var state = null;
  var map = null;
  var renderer = null;
  var view = { scale: 1, x: 0, y: 0 };
  var fitScale = 1;          // the scale at which the whole world fits the map band
  var STEP = 1.6;            // one zoom step, the same step a double tap takes
  var PROVINCE_ZOOM = 2.2;   // the spec's zoom when a province drawer opens
  var DRAWER_SHIFT = 120;    // dp the map slides so an open drawer does not sit on the selection
  var MIN_SCALE = 0.2;   // replaced by the fit scale as soon as the map knows its size
  var MAX_SCALE = 24;
  var canvas = null, ctx = null, dpr = 1;
  var selectedProvince = -1;
  var clockTimer = null;
  var speed = 2;
  var running = false;

  var SPEED_MS = { 1: 1600, 2: 900, 3: 500, 4: 260, 5: 120 };

  function $(id) { return document.getElementById(id); }

  // Every element write goes through this: a missing node must never break a screen, it must simply do nothing.
  function setText(id, text) {
    var node = $(id);
    if (node) node.textContent = text;
    return node;
  }

  function setHtml(id, html) {
    var node = $(id);
    if (node) node.innerHTML = html;
    return node;
  }

  // one ripple per press, on the element itself, drawn with a transform so it stays on the GPU
  document.addEventListener('pointerdown', function (event) {
    var button = event.target && event.target.closest ? event.target.closest('.btn, .hud-btn, .hud-stat') : null;
    if (!button) return;
    var rect = button.getBoundingClientRect();
    var ripple = document.createElement('span');
    ripple.className = 'ripple';
    var size = Math.max(rect.width, rect.height);
    ripple.style.width = ripple.style.height = size + 'px';
    ripple.style.left = (event.clientX - rect.left - size / 2) + 'px';
    ripple.style.top = (event.clientY - rect.top - size / 2) + 'px';
    button.appendChild(ripple);
    global.setTimeout(function () { if (ripple.parentNode) ripple.parentNode.removeChild(ripple); }, 460);
  }, { passive: true });

  function digits(value) {
    var text = String(value);
    var out = '';
    for (var i = 0; i < text.length; i++) {
      var code = text.charCodeAt(i);
      out += (code >= 48 && code <= 57) ? String.fromCharCode(0x0660 + (code - 48)) : text[i];
    }
    return out;
  }

  /* A number the reader sees: Arabic-Indic digits, one decimal, and the sign inside an LTR isolate so a
     minus stays on the left of the number instead of jumping to the other side of an RTL line. */
  function number(value, decimals) {
    var n = Number(value);
    if (isNaN(n)) return '';
    var text = n.toFixed(decimals == null ? 1 : decimals);
    if (text.indexOf('.') >= 0) text = text.replace(/0+$/, '').replace(/\.$/, '');
    var negative = text.charAt(0) === '-';
    if (negative) text = text.substring(1);
    return '<bdi dir="ltr">' + (negative ? '\u2212' : '') + digits(text) + '</bdi>';
  }

  var era = '2026';
  var mapEra = null;

  function showError(message) {
    var banner = $('error-banner');
    if (!banner) return;
    banner.textContent = message;
    banner.classList.remove('hidden');
    document.body.classList.add('has-error');
  }

  function clearError() {
    var banner = $('error-banner');
    if (banner) banner.classList.add('hidden');
    document.body.classList.remove('has-error');
  }

  function loadNations(which) {
    var inlined = global.GS_NATIONS && global.GS_NATIONS[which];
    if (inlined && inlined.nations && inlined.nations.length) return Promise.resolve(inlined);
    return fetch('nations-' + which + '.json').then(function (response) {
      if (!response.ok) throw new Error('nations-' + which + '.json: ' + response.status);
      return response.json();
    });
  }

  /* The start screen never waits on the engine. The nation list is a bundled asset, so it appears even when the
     bridge is missing, throws, or answers nothing; the engine only upgrades what is already on screen. */
  function boot() {
    loadNations(era).then(function (data) {
      buildStart(data.nations);
      $('start').classList.remove('hidden');
      window.__ready = true;
    }).catch(function (error) {
      window.__ready = true;
      showError('قائمة الدول مش موجودة: ' + error.message);
    });

    GS.call('boot').then(function () {
      window.__bridge = 'ok';
      clearError();
    }).catch(function (error) {
      var text = (error && error.message) ? error.message : String(error);
      window.__bridge = 'failed: ' + text;
      showError('المحرّك مش راد (' + text + '). القائمة تحت من ملفات اللعبة، لكن بدء المباراة محتاج المحرّك.');
    });
  }

  function buildStart(nations) {
    var eraRow = $('era-row');
    eraRow.innerHTML = '';
    [['2026', '2026'], ['1936', '1936']].forEach(function (pair) {
      var button = document.createElement('button');
      button.className = 'btn' + (pair[0] === era ? ' active' : '');
      button.dataset.era = pair[0];
      button.textContent = pair[1];
      button.onclick = function () {
        if (pair[0] === era) return;
        switchEra(pair[0]);
      };
      eraRow.appendChild(button);
    });
    setText('start-year', era === '1936' ? '1936' : '2026');

    var list = $('nation-list');
    list.innerHTML = '';
    (nations || []).forEach(function (nation) {
      var row = document.createElement('div');
      row.className = 'nation-row';
      row.dataset.tag = nation.tag;
      var flag = document.createElement('img');
      flag.className = 'flag';
      flag.src = GS.flagUrl(nation.tag);
      flag.alt = '';
      var name = document.createElement('div');
      name.className = 'nation-name';
      name.textContent = nation.nameArabic || nation.name;
      var count = document.createElement('div');
      count.className = 'nation-count';
      count.textContent = digits(nation.provinces) + ' ولاية';
      row.appendChild(flag);
      row.appendChild(name);
      row.appendChild(count);
      row.onclick = function () { startGame(nation.tag); };
      list.appendChild(row);
    });
    if (!nations || !nations.length) showError('مفيش دول في السيناريو ده.');
  }

  function switchEra(next) {
    loadNations(next).then(function (data) {
      era = next;
      buildStart(data.nations);
    }).catch(function (error) {
      showError('مش قادر أحمّل سيناريو ' + next + ': ' + error.message);
    });
  }

  function startGame(tag) {
    var ready = (map && mapEra === era) ? Promise.resolve() : GS.call('map', { era: era }).then(function (payload) {
      if (!payload || !payload.base64) throw new Error('map payload empty');
      map = GSMap.parseBase64(payload.base64);
      mapEra = era;
      renderer = new GSMap.MapRenderer(map);
    });
    return ready.then(function () {
      var cheatsBox = $('cheats-check');
      return GS.call('newgame', { tag: tag, era: era, cheats: !!(cheatsBox && cheatsBox.checked) });
    }).then(function (payload) {
      if (!payload || !payload.ok) throw new Error((payload && payload.error) || 'newgame failed');
      state = payload.state;
      $('start').classList.add('hidden');
      $('game').classList.remove('hidden');
      setupCanvas();
      centreOnPlayer();
      refresh();
      var fromScale = Math.max(MIN_SCALE, view.scale * 0.55);
      var targetX = view.x, targetY = view.y, targetScale = view.scale;
      var rectNow = canvas.getBoundingClientRect();
      view.scale = fromScale;
      view.x = rectNow.width / 2 - (rectNow.width / 2 - targetX) * (fromScale / targetScale);
      view.y = rectNow.height / 2 - (rectNow.height / 2 - targetY) * (fromScale / targetScale);
      draw();
      animateView(targetScale, targetX, targetY, 900);
      // the vector paths are only needed once the player zooms in; build them while the first frame settles
      global.setTimeout(function () { if (renderer) renderer.warmPaths(); }, 600);
    }).catch(function (error) {
      var text = (error && error.message) ? error.message : String(error);
      showError('مش قادر أبدأ المباراة: ' + text);
      openSheet('مش قادر أبدأ', '<p class="muted">المحرّك مردّش على طلب بدء المباراة. جرّب تقفل اللعبة وتفتحها تاني.</p><p class="muted">' + digits(text) + '</p>');
    });
  }

  function setupCanvas() {
    canvas = $('map');
    dpr = Math.min(global.devicePixelRatio || 1, 2);
    resize();
    global.addEventListener('resize', resize);
    $('act-recruit').onclick = function () { runAction({ id: 'recruit', label: 'تعبئة' }); };
    $('act-move').onclick = function () { runAction({ id: 'move', label: 'تحريك' }); };
    $('act-build').onclick = function () { setActionRow('build'); };
    $('act-details').onclick = function () { showDetails(); };
    $('action-close').onclick = function () { $('actionbar').classList.add('hidden'); };
    $('act-select').onclick = function () { startBrush(); };
    $('act-clear').onclick = function () {
      GS.call('clearselection', {}).then(function (payload) {
        if (payload && payload.state) { state = payload.state; refresh(); }
        $('act-clear').classList.add('hidden');
      });
    };
    $('hud-alliance').onclick = function () { showAlliance(); };
    Array.prototype.forEach.call(document.querySelectorAll('.rail-item'), function (button) {
      button.onclick = function () { railSection(button.getAttribute('data-rail'), button); };
    });
    $('tab-army').onclick = function () { railSection('military', null); };
    $('tab-navy').onclick = function () { railSection('navy', null); };
    $('tab-air').onclick = function () { railSection('air', null); };
    $('tab-research').onclick = function () { railSection('research', null); };
    $('tab-constitution').onclick = function () { railSection('politics', null); };
    $('tab-diplomacy').onclick = function () { openDiplomacy(); };
    $('tab-intel').onclick = function () { railSection('intel', null); };
    $('hud-build').onclick = function () {
      if (!currentPanel) { openSheet('بناء', '<p class="muted">Pick a province on the map first, or use Select provinces.</p>'); return; }
      $('actionbar').classList.remove('hidden');
      setActionRow('build');
      renderBuildStrip();
    };
    $('brush-ok').onclick = function () { confirmBrush(); };
    $('brush-cancel').onclick = function () { stopBrush(); };
    canvas.addEventListener('pointerdown', onPointerDown);
    canvas.addEventListener('pointermove', onPointerMove);
    canvas.addEventListener('pointerup', onPointerUp);
    canvas.addEventListener('wheel', function (event) {
      event.preventDefault();
      zoomAt(event.offsetX, event.offsetY, event.deltaY > 0 ? 0.9 : 1.1);
    }, { passive: false });
  }

  function resize() {
    if (!canvas) return;
    var rect = canvas.getBoundingClientRect();
    canvas.width = Math.round(rect.width * dpr);
    canvas.height = Math.round(rect.height * dpr);
    ctx = canvas.getContext('2d');
    draw();
  }

  function centreOnPlayer() {
    if (!state || !state.player) return;
    var nation = map.nations.find(function (n) { return n.tag === state.player.tag; });
    if (!nation) return;
    renderer.setPlayer(nation.id);
    var province = map.provinces[nation.capital] || map.provinces[0];
    var point = renderer.project(province.cx, province.cy, renderer.width, renderer.height);
    var rect = canvas.getBoundingClientRect();
    fitScale = Math.min(rect.width / renderer.width, rect.height / renderer.height);
    // the spec wants the opening view one step closer than the fit, so the capital and its neighbours read
    view.scale = Math.min(Math.max(fitScale * STEP, MIN_SCALE), MAX_SCALE);
    view.x = rect.width / 2 - point[0] * view.scale;
    view.y = rect.height / 2 - point[1] * view.scale;
  }

  function draw() {
    if (!ctx || !state) return;
    var rect = canvas.getBoundingClientRect();
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    var theme = document.documentElement.getAttribute('data-theme');
    var night = theme === 'night' || theme === 'navy';
    ctx.fillStyle = night ? '#101820' : '#C6D6D5';
    ctx.fillRect(0, 0, rect.width, rect.height);
    if (!renderer.base) return;
    ctx.imageSmoothingEnabled = true;
    ctx.drawImage(renderer.base, view.x, view.y, renderer.width * view.scale, renderer.height * view.scale);
    if (night) {
      ctx.save();
      ctx.fillStyle = theme === 'navy' ? 'rgba(6, 12, 20, 0.55)' : 'rgba(10, 16, 22, 0.46)';
      ctx.fillRect(view.x, view.y, renderer.width * view.scale, renderer.height * view.scale);
      ctx.restore();
    }

    // above the zoom threshold the provinces are redrawn as vectors, so the edges stay crisp instead of blurring
    if (view.scale > GSMap.MapRenderer.VectorThreshold) {
      var ownersNow = state.owners ? ownersFromBase64(state.owners) : null;
      var controllersNow = state.controllers ? ownersFromBase64(state.controllers) : null;
      renderer.drawVectors(ctx, ownersNow, controllersNow, selectedProvince, view, rect, dpr);
    }

    // the drawing pass after the cached map: waterways, then army tokens, both in screen space
    ctx.save();
    ctx.translate(view.x, view.y);
    ctx.scale(view.scale, view.scale);
    renderer.drawCanals(ctx, view.scale);
    ctx.restore();

    drawProvinceLabels(ctx, rect);
    if (state.armies && state.armies.length) {
      var screenArmies = [];
      for (var a = 0; a < state.armies.length; a++) {
        var army = state.armies[a];
        screenArmies.push({
          id: army.id, nation: army.nation, province: army.province, strength: army.strength,
          tanks: army.tanks || 0, planes: army.planes || 0,
          moveTarget: army.moveTarget == null ? -1 : army.moveTarget,
          progress: army.progress || 0, mine: !!army.mine
        });
      }
      renderer.drawArmies(ctx, screenArmies, function (lon, lat) {
        var point = renderer.project(lon, lat, renderer.width, renderer.height);
        return [view.x + point[0] * view.scale, view.y + point[1] * view.scale];
      }, view.scale);
    }

    // the multi-selection, drawn where it was picked, and the rectangle while a drag is in progress
    if (state && state.selection && state.selection.length) {
      for (var s = 0; s < state.selection.length; s++) {
        var pickedProvince = map.provinces[state.selection[s]];
        if (!pickedProvince || pickedProvince.cx == null) continue;
        var pickedPoint = renderer.project(pickedProvince.cx, pickedProvince.cy, renderer.width, renderer.height);
        var px = view.x + pickedPoint[0] * view.scale, py = view.y + pickedPoint[1] * view.scale;
        ctx.save();
        ctx.beginPath();
        ctx.arc(px, py, 3.4, 0, Math.PI * 2);
        ctx.fillStyle = '#D9A33C';
        ctx.fill();
        ctx.lineWidth = 1.2;
        ctx.strokeStyle = '#38342A';
        ctx.stroke();
        ctx.restore();
      }
    }
    if (brushMode && brushLayer) {
      ctx.save();
      ctx.drawImage(brushLayer, view.x, view.y, brushLayer.width * view.scale, brushLayer.height * view.scale);
      ctx.restore();
    }
    if (boxDrag && boxDrag.moved) {
      ctx.save();
      ctx.fillStyle = 'rgba(217,163,60,0.18)';
      ctx.strokeStyle = '#A8442F';
      ctx.lineWidth = 1.5;
      var bx = Math.min(boxDrag.x, boxDrag.curX), by = Math.min(boxDrag.y, boxDrag.curY);
      var bw = Math.abs(boxDrag.curX - boxDrag.x), bh = Math.abs(boxDrag.curY - boxDrag.y);
      ctx.fillRect(bx, by, bw, bh);
      ctx.strokeRect(bx, by, bw, bh);
      ctx.restore();
    }
  }

  // Province names are on the map all the time, not only after a tap. The labels thin out as you zoom out so the
  // map stays readable and the frame stays cheap: one label per screen cell, nearest to the centre first.
  function drawProvinceLabels(ctx, rect) {
    if (!map || !state || !state.owners) return;
    if (view.scale < 0.42) return;
    var owners = ownersFromBase64(state.owners);
    var mine = myNationId();
    var cells = {};
    var drawn = 0;
    var fontSize = view.scale > 2.2 ? 11 : 9.5;
    ctx.save();
    ctx.font = '600 ' + fontSize + 'px Cairo, system-ui, sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    var budget = view.scale < 0.9 ? 40 : 70;
    for (var i = 0; i < map.provinces.length && drawn < budget; i++) {
      var province = map.provinces[i];
      if (province.cx == null) continue;
      var point = renderer.project(province.cx, province.cy, renderer.width, renderer.height);
      var x = view.x + point[0] * view.scale, y = view.y + point[1] * view.scale;
      if (x < 24 || y < 24 || x > rect.width - 24 || y > rect.height - 24) continue;
      var cellX = Math.floor(x / (view.scale < 0.9 ? 96 : 78)), cellY = Math.floor(y / (view.scale < 0.9 ? 30 : 26));
      var key = cellX + ':' + cellY;
      if (cells[key]) continue;
      cells[key] = true;
      var owner = owners[i];
      var label = province.nameArabic || province.name;
      if (!label) continue;
      ctx.globalAlpha = owner === mine ? 0.95 : 0.72;
      ctx.lineWidth = 2.6;
      ctx.strokeStyle = 'rgba(12, 16, 20, 0.55)';
      ctx.strokeText(label, x, y);
      ctx.fillStyle = owner === mine ? '#F6EEDC' : '#E7DFD0';
      ctx.fillText(label, x, y);
      drawn++;
    }
    ctx.restore();
  }

  function ownersFromBase64(base64) {
    var binary = atob(base64);
    var bytes = new Uint8Array(binary.length);
    for (var i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    return bytes;
  }

  var interacting = 0;
  var pendingState = null;

  function markInteraction() {
    interacting++;
    global.clearTimeout(markInteraction.timer);
    markInteraction.timer = global.setTimeout(function () {
      interacting = 0;
      if (pendingState) { state = pendingState; pendingState = null; refresh(); }
    }, 140);
  }

  function refresh() {
    if (!state) return;
    if (interacting > 0) { pendingState = state; return; }
    var owners = ownersFromBase64(state.owners);
    var controllers = ownersFromBase64(state.controllers);
    renderer.buildOwners(owners, controllers, selectedProvince);

    setText('hud-nation', state.player.nameArabic);
    setHtml('hud-date', '<svg class="ic"><use href="#ic-clock"/></svg>' + escapeHtml(state.date));
    setHtml('hud-stats', statRows(state.player));
    Array.prototype.forEach.call($('hud-stats').querySelectorAll('button[data-stat]'), function (button) {
      var key = button.getAttribute('data-stat');
      button.onclick = function () { showStat(key); };
      var valueEl = button.querySelector('.stat-value');
      var current = valueEl ? parseInt(valueEl.textContent.replace(/[^0-9]/g, ''), 10) : NaN;
      var previous = lastStatValues[key];
      if (previous != null && !isNaN(current) && current !== previous) animateStat(button, key, previous, current);
      if (!isNaN(current)) lastStatValues[key] = current;
    });
    if (state.atWar && state.atWar.length) setText('hud-war', 'حرب: ' + state.atWar.join('، '));
    else setText('hud-war', '');
    $('hud-flag').src = GS.flagUrl(state.player.tag);
    var hour = state.tick % 24;
    var turn = Math.floor(state.tick / 24) + 1;
    setText('hud-turn', 'الدورة ' + digits(turn) + ' · ' +
      digits(Math.floor(hour / 10)) + digits(hour % 10) + ':٠٠');
    setText('clock-button', running ? '❚❚' : '▶');
    setHtml('speed-button', 'السرعة <b>' + digits(speed) + '</b>');
    if (state.message) setText('action-message', state.message);
    var ticker = $('ticker');
    if (ticker) {
      var line = (state.atWar && state.atWar.length ? 'حرب مع ' + state.atWar.join('، ') + ' · ' : '') +
        (state.message || ('الدورة ' + digits(Math.floor(state.tick / 24) + 1) + ' · ' + state.date));
      if (ticker.getAttribute('data-line') !== line) {
        ticker.setAttribute('data-line', line);
        ticker.innerHTML = '<span>' + escapeHtml(line) + '</span>';
      }
    }
    draw();
  }


  // every number on the bar says what it is, and the ones that move say how fast and over what period
  var lastStatValues = {};

  function animateStat(button, key, from, to) {
    if (from === to || !isFinite(from) || !isFinite(to)) return;
    var valueEl = button.querySelector('.stat-value');
    if (!valueEl) return;
    valueEl.classList.add('counting');
    valueEl.classList.add(to > from ? 'up' : 'down');
    var start = 0;
    var step = function (now) {
      if (!start) start = now;
      var t = Math.min(1, (now - start) / 420);
      var eased = 1 - Math.pow(1 - t, 2);
      valueEl.textContent = digits(Math.round(from + (to - from) * eased));
      if (t < 1) global.requestAnimationFrame(step);
      else {
        valueEl.textContent = digits(to);
        valueEl.classList.remove('counting');
        global.setTimeout(function () { valueEl.classList.remove('up', 'down'); }, 700);
      }
    };
    global.requestAnimationFrame(step);
  }

  function statRows(player) {
    var rates = player.rates || { period: 'monthly', periodShort: '/mo', treasury: 0, manpower: 0 };
    var rows = [
      { label: 'Treasury', icon: 'ic-treasury', value: player.treasury, rate: rates.treasury },
      { label: 'Soldiers', icon: 'ic-soldiers', value: player.manpower, rate: rates.manpower },
      { label: 'Provinces', icon: 'ic-provinces', value: player.provinces, rate: null },
      { label: 'Stability', icon: 'ic-stability', value: player.stability, rate: null },
      { label: 'Exhaustion', icon: 'ic-production', value: player.exhaustion, rate: null }
    ];
    var html = '';
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i];
      html += '<button class="hud-stat" data-stat="' + row.label + '" aria-label="' + row.label + '">' +
              '<svg class="ic"><use href="#' + row.icon + '"/></svg>' +
              '<span class="stat-value">' + digits(row.value) + '</span>';
      if (row.rate != null && row.rate !== 0) {
        var sign = row.rate > 0 ? '+' : '−';
        html += '<span class="rate ' + (row.rate > 0 ? 'up' : 'down') + '">' + sign + digits(Math.abs(row.rate)) +
                (rates.periodShort || (' ' + rates.period)) + '</span>';
      }
      html += '</button>';
    }
    return html;
  }

  var LEGEND = [
    ['خزينة', 'فلوسك في الصندوق. بتزيد من الضرايب اللي بتجبها الولايات اللي تحت إيدك، وبتنقص بمصاريف الجيش.'],
    ['جنود', 'الرجالة اللي تقدر تجنّدها. بتزيد كل شهر من سكان ولاياتك، وأي جيش جديد بياخد منها.'],
    ['ولايات', 'عدد الولايات اللي بتحكمها فعلاً، مش اللي بتطالب بيها.'],
    ['استقرار', 'هدوء البلد من ١٠٠. لو نزل، القلاقل بتزيد والولايات ممكن تقع من إيدك.'],
    ['إنهاك', 'تعب الحرب. بيزيد وانت بتتحارب، وبيقوّي الخصم عليك، وبينزل لما تسيب الحرب.'],
    ['الرقم الصغير', 'التغيير كل شهر في اللعبة: + يعني بيزيد، − يعني بينقص.']
  ];

  // tapping a number explains it and shows what moves it right now, so nothing on the bar is just a label
  // the alliance screen: the bloc's mark, its level and power, the members, and who can be asked in
  // The rail and the bottom strip open a section. A section that has its screen opens it; one that does not yet
  // says so and lists what it will carry, which is the honest version of a button that would otherwise do nothing.
  var SECTIONS = {
    diplomacy: { name: 'Diplomacy', open: function () { openDiplomacy(); } },
    economy: { name: 'Economy', open: function () { showDebts(); } },
    military: { name: 'Military', open: function () { showArmySection(); } },
    navy: { name: 'Navy', soon: 'fleets, submarines and naval bases' },
    air: { name: 'Air Force', soon: 'air defence and missiles' },
    build: { name: 'Construction', open: function () { buildFromRail(); } },
    research: { name: 'Research', soon: 'a research tree' },
    politics: { name: 'Politics', open: function () { showNationSheet(); } },
    society: { name: 'Society', soon: 'constitution, elections and the press' },
    world: { name: 'World', open: function () { showOrganizations(); } },
    intel: { name: 'Intelligence', soon: 'spies and covert operations' },
    settings: { name: 'Settings', open: function () { menu(); } }
  };

  function railSection(id, button) {
    var section = SECTIONS[id];
    if (button) {
      Array.prototype.forEach.call(document.querySelectorAll('.rail-item'), function (other) {
        other.classList.toggle('on', other === button);
      });
    }
    if (!section) return;
    if (section.open) { section.open(); return; }
    openSheet(section.name, '<p class="muted">This section is not built yet. Coming in it: ' + escapeHtml(section.soon) + '.</p>');
  }

  function showArmySection() {
    var panel = currentPanel;
    if (!panel || panel.army == null) { openSheet('Army', '<p class="muted">Pick an army on the map first.</p>'); return; }
    GSApp.selectArmy(panel.army);
  }

  function buildFromRail() {
    if (!currentPanel) { openSheet('Construction', '<p class="muted">Pick a province on the map first, or use Select provinces.</p>'); return; }
    $('actionbar').classList.remove('hidden');
    setActionRow('build');
    renderBuildStrip();
  }

  function showNationSheet() {
    setText('sheet-title', state.player.nameArabic + ' · ' + state.date);
    showNation();
  }

  function showAlliance() {
    GS.call('alliancescreen', {}).then(function (payload) {
      if (!payload || !payload.ok) { openSheet('Alliance', '<p class="muted">Cannot read the alliance.</p>'); return; }
      if (!payload.has) {
        openSheet('Alliance', '<p class="muted">You are not in a bloc. Blocs are built from the diplomacy screen.</p>');
        return;
      }
      var html = '<div class="alliance-head"><span class="alliance-emblem">' +
        '<img src="' + GS.flagUrl(payload.emblemTag || '') + '" alt=""></span>' +
        '<div><div class="alliance-name">' + escapeHtml(payload.name) + '</div>' +
        '<div class="muted">المستوى ' + digits(payload.level) + ' من ٥ · القوة ' + digits(payload.power) + '</div></div></div>';
      html += '<h4>الأعضاء (' + digits((payload.members || []).length) + ')</h4>';
      (payload.members || []).forEach(function (member) {
        html += '<div class="row"><span>' + escapeHtml(member.name) + (member.mine ? ' (انت)' : '') +
          (member.atWar ? ' · في حرب' : '') + '</span><span>' + digits(member.provinces) + ' ولاية · ' +
          digits(member.strength) + ' ألف</span></div>';
        if (!member.mine) {
          html += '<div class="alliance-actions">' +
            '<button class="btn small icon-only" data-aid="' + member.tag + '" data-kind="0" aria-label="مساعدة بفلوس">' +
            '<svg class="ic"><use href="#ic-coin"/></svg><b>٤٠</b></button>' +
            '<button class="btn small icon-only" data-aid="' + member.tag + '" data-kind="1" aria-label="مساعدة بسلاح">' +
            '<svg class="ic"><use href="#ic-weapons"/></svg><b>١٠</b></button></div>';
        }
      });
      html += '<h4>ممكن ينضم</h4>';
      var candidates = payload.candidates || [];
      if (!candidates.length) html += '<p class="muted">No nation close enough to ask in right now.</p>';
      candidates.forEach(function (candidate) {
        html += '<div class="row"><span>' + escapeHtml(candidate.name) + '</span><span>' + digits(candidate.provinces) +
          ' ولاية</span></div><div class="alliance-actions">' +
          '<button class="btn small icon-only" data-invite="' + candidate.tag + '"' +
          (candidate.affordable ? '' : ' disabled') + ' aria-label="دعوة">' +
          '<svg class="ic"><use href="#ic-invite"/></svg><b>' + digits(payload.inviteCost) + '</b></button></div>';
      });
      openSheet('Alliance', html);
      Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-invite]'), function (button) {
        button.onclick = function () {
          GS.call('invite', { tag: button.getAttribute('data-invite') }).then(function (response) {
            if (response && response.state) { state = response.state; refresh(); }
            if (response && response.message) openSheet('Alliance', '<p class="muted">' + escapeHtml(response.message) + '</p>');
            else showAlliance();
          });
        };
      });
      Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-aid]'), function (button) {
        button.onclick = function () {
          var weapons = button.getAttribute('data-kind') === '1';
          GS.call('aid', { tag: button.getAttribute('data-aid'), amount: weapons ? 10 : 40, kind: weapons ? 1 : 0 })
            .then(function (response) {
              if (response && response.state) { state = response.state; refresh(); }
              showAlliance();
            });
        };
      });
    });
  }

  // the international bodies: each one with its membership, what it pays, and where you stand in it
  // the debt screen: what you owe, what you are owed, and what money costs you today
  function showDebts() {
    GS.call('debts', {}).then(function (payload) {
      if (!payload || !payload.ok) { openSheet('Debt', '<p class="muted">Cannot read the debt ledger.</p>'); return; }
      var html = '<div class="row"><span>عليك</span><span>' + digits(payload.owed) + '</span></div>' +
        '<div class="row"><span>لك</span><span>' + digits(payload.lent) + '</span></div>' +
        '<div class="row"><span>الفايدة المعروضة لك</span><span>' + digits(payload.rate / 10) + '٪</span></div>';
      if (payload.imfMember) {
        html += '<div class="alliance-actions"><button class="btn small icon-only" data-imf="200" aria-label="قرض من الصندوق">' +
          '<svg class="ic"><use href="#ic-coin"/></svg><b>٢٠٠</b></button></div>' +
          '<div class="muted">شرط الصندوق: ضرائب ' + digits(payload.imfFloor) + '٪ على الأقل، ومفيش حرب.</div>';
      }
      if ((payload.myLoans || []).length) {
        html += '<h4>عليك</h4>';
        payload.myLoans.forEach(function (loan) {
          html += '<div class="row"><span>' + escapeHtml(loan.who) + (loan.defaulted ? ' · تعثّر' : '') +
            '</span><span>' + digits(loan.outstanding) + ' · ' + digits(loan.payment) + '/شهر</span></div>';
        });
      }
      if ((payload.theirLoans || []).length) {
        html += '<h4>لك</h4>';
        payload.theirLoans.forEach(function (loan) {
          html += '<div class="row"><span>' + escapeHtml(loan.who) + '</span><span>' + digits(loan.outstanding) + '</span></div>';
        });
      }
      if ((payload.borrowers || []).length) {
        html += '<h4>ممكن تسلّف</h4>';
        payload.borrowers.forEach(function (nation) {
          html += '<div class="row"><span>' + escapeHtml(nation.name) + '</span><span>' + digits(nation.rate / 10) + '٪</span></div>' +
            '<div class="alliance-actions"><button class="btn small icon-only" data-lend="' + nation.tag + '" data-rate="' + nation.rate +
            '" aria-label="سلّف"><svg class="ic"><use href="#ic-coin"/></svg><b>١٠٠</b></button></div>';
        });
      }
      openSheet('Debt', html);
      Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-imf]'), function (button) {
        button.onclick = function () {
          GS.call('imfloan', { amount: parseInt(button.getAttribute('data-imf'), 10) }).then(function (response) {
            if (response && response.state) { state = response.state; refresh(); }
            showDebts();
          });
        };
      });
      Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-lend]'), function (button) {
        button.onclick = function () {
          GS.call('lend', { tag: button.getAttribute('data-lend'), amount: 100, rate: parseInt(button.getAttribute('data-rate'), 10) })
            .then(function (response) {
              if (response && response.state) { state = response.state; refresh(); }
              showDebts();
            });
        };
      });
    });
  }

  function showOrganizations() {
    GS.call('organizations', {}).then(function (payload) {
      if (!payload || !payload.ok) { openSheet('International Organizations', '<p class="muted">Cannot read the organizations.</p>'); return; }
      var rows = payload.rows || [];
      var html = '<div class="row"><span>مضاعف دخلك من العضويات</span><span>×' + number(payload.incomeMultiplier, 2) + '</span></div>';
      if (payload.sanctioned) html += '<p class="muted">انت تحت عقوبات: دخلك بينقص ربع، والاستقرار بينزل كل شهر.</p>';
      rows.forEach(function (org) {
        var status = org.suspended ? 'موقوف' : (org.member ? 'عضو' : 'مش عضو');
        html += '<div class="item"><div class="row"><span><b>' + escapeHtml(org.name) + '</b> · ' + escapeHtml(org.founded) +
          '</span><span>' + digits(org.count) + ' · ' + status + '</span></div>' +
          '<div class="muted">' + (org.tradeBonus > 0 ? 'دخل +' + Math.round(org.tradeBonus * 100) + '٪ · ' : '') +
          (org.stability > 0 ? 'استقرار +' + digits(org.stability) + ' شهريًا' : 'من غير ميزة مباشرة') + '</div>' +
          '<button class="btn small" data-org="' + org.id + '">الأعضاء</button></div>';
      });
      openSheet('International Organizations', html);
      Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-org]'), function (button) {
        button.onclick = function () {
          var id = button.getAttribute('data-org');
          var org = null;
          rows.forEach(function (row) { if (row.id === id) org = row; });
          if (!org) return;
          var body = '';
          (org.members || []).forEach(function (member) {
            body += '<div class="row"><span>' + escapeHtml(member.name) + '</span><span>' +
              (member.suspended ? 'موقوف' : (member.sanctioned ? 'عقوبات' : '')) + '</span></div>';
          });
          openSheet(org.name, body);
        };
      });
    });
  }

  function showStat(label) {
    var player = state && state.player;
    if (!player) return;
    var rates = player.rates || { period: 'monthly', periodShort: '/mo', treasury: 0, manpower: 0 };
    var entry = null;
    for (var i = 0; i < LEGEND.length; i++) if (LEGEND[i][0] === label) entry = LEGEND[i];
    var value = '';
    if (label === 'خزينة') value = digits(player.treasury) + ' · ' + change(rates.treasury, rates.periodShort || rates.period);
    if (label === 'جنود') value = digits(player.manpower) + ' · ' + change(rates.manpower, rates.periodShort || rates.period);
    if (label === 'ولايات') value = digits(player.provinces);
    if (label === 'استقرار') value = digits(player.stability);
    if (label === 'إنهاك') value = digits(player.exhaustion);
    var html = '<p class="muted">' + (entry ? entry[1] : '') + '</p><div class="row"><span>دلوقتي</span><span>' + value + '</span></div>';
    openSheet(label, html);
  }

  function showLegend() {
    var html = '';
    for (var i = 0; i < LEGEND.length; i++) {
      html += '<div class="legend-row"><b>' + LEGEND[i][0] + '</b><span>' + LEGEND[i][1] + '</span></div>';
    }
    openSheet('إيه الأرقام اللي فوق؟', html);
  }


  var TABS = ['tab-army', 'tab-navy', 'tab-air', 'tab-research', 'tab-constitution', 'tab-diplomacy', 'tab-intel', 'tab-menu'];

  function setTab(id) {
    for (var i = 0; i < TABS.length; i++) {
      var tab = $(TABS[i]);
      if (tab) tab.classList.toggle('active', TABS[i] === id);
    }
  }

  // the nation drawer: what the country is, in the same labelled-cell language as the top bar
  function showNation() {
    var player = state && state.player;
    if (!player) return;
    var rates = player.rates || { period: 'monthly', periodShort: '/mo', treasury: 0, manpower: 0 };
    var cells = [
      ['خزينة', digits(player.treasury), change(rates.treasury, rates.periodShort || rates.period)],
      ['جنود', digits(player.manpower), change(rates.manpower, rates.periodShort || rates.period)],
      ['ولايات', digits(player.provinces), ''],
      ['استقرار', digits(player.stability), ''],
      ['إنهاك', digits(player.exhaustion), ''],
      ['سمعة', digits(player.reputation), ''],
      ['ضرائب', digits(player.taxRate == null ? 40 : player.taxRate) + '٪', ''],
      ['غذاء', digits(player.food), ''],
      ['مياه', digits(player.water), ''],
      ['سلع', digits(player.goods), ''],
      ['سلاح', digits(player.weapons), ''],
      ['حرب', (state.atWar && state.atWar.length) ? String(state.atWar.length) : '٠', '']
    ];
    // the government block leads the drawer: what the country runs now, and what switching would change
    var html = allianceBlock(player) + peaceOfferBlock(player) + demandBlock(player) + governmentBlock(player) + ministryBlock(player) + nuclearBlock(player) + '<div class="nation-grid">';
    for (var i = 0; i < cells.length; i++) {
      html += '<div class="stat"><span class="stat-label">' + cells[i][0] + '</span><span class="stat-value">' +
              cells[i][1] + '</span>' + cells[i][2] + '</div>';
    }
    html += '</div>';
    if (state.atWar && state.atWar.length) html += '<p class="muted">في حرب مع: ' + state.atWar.join('، ') + '</p>';
    setText('sheet-title', player.nameArabic + ' · ' + state.date);
    setHtml('sheet-body', html);
    $('sheet').classList.remove('hidden');
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-peace]'), function (button) {
      button.onclick = function () {
        var method = button.getAttribute('data-peace') === 'accept' ? 'acceptpeace' : 'refusepeace';
        GS.call(method, {}).then(function (response) {
          if (response && response.state) { state = response.state; refresh(); }
          showNation();
        });
      };
    });
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-demand]'), function (button) {
      button.onclick = function () {
        var method = button.getAttribute('data-demand') === 'accept' ? 'acceptsubmission' : 'refusesubmission';
        GS.call(method, {}).then(function (response) {
          if (response && response.state) { state = response.state; refresh(); }
          if (response && response.message) setText('action-message', response.message);
          showNation();
        });
      };
    });
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-nuclear]'), function (button) {
      button.onclick = function () {
        GS.call('fundnuclear', {}).then(function (response) {
          if (response && response.state) { state = response.state; refresh(); }
          if (response && response.message) setText('action-message', response.message);
          showNation();
        });
      };
    });
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-minister]'), function (button) {
      button.onclick = function () {
        GS.call('minister', { portfolio: parseInt(button.getAttribute('data-minister'), 10) }).then(function (response) {
          if (response && response.state) { state = response.state; refresh(); }
          showNation();
        });
      };
    });
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-gov]'), function (button) {
      button.onclick = function () {
        GS.call('government', { kind: parseInt(button.getAttribute('data-gov'), 10) }).then(function (response) {
          if (response && response.state) { state = response.state; refresh(); }
          showNation();
        });
      };
    });
  }

  // the form of government: what it is now, and what switching to each other form would do
  function governmentBlock(player) {
    var forms = player.governments || [];
    var cost = player.governmentCost || 0;
    var html = '<div class="gov-block"><div class="gov-now">الحكم: <b>' + (player.governmentName || '—') +
      '</b><span class="gov-cost">التغيير بيكلّف ' + digits(cost) + '</span></div>' +
      (player.stateReligion ? '<div class="gov-now">دين الدولة: <b>' + player.stateReligion + '</b>' +
        '<span class="gov-cost">الولايات اللي على دين تاني بتقلق</span></div>' : '');
    for (var i = 0; i < forms.length; i++) {
      var form = forms[i];
      var current = form.kind === player.government;
      var affordable = player.treasury >= cost;
      html += '<div class="gov-row"><div class="gov-titles"><span class="gov-name">' + form.name + '</span>' +
        '<span class="gov-explain">' + form.explain + '</span></div>' +
        (current ? '<span class="dip-chip ally">الحالي</span>' :
          '<button class="btn small" data-gov="' + form.kind + '"' + (affordable ? '' : ' disabled') +
          ' title="' + (affordable ? 'غيّر لـ' + form.name : 'الخزينة مش كفاية') + '">غيّر</button>') +
        '</div>';
    }
    html += '</div>';
    return html;
  }

  // the player's alliance bloc: its name, how many stand with him, and what the bond actually does
  function allianceBlock(player) {
    var a = player.alliance;
    if (!a) return '';
    return '<div class="gov-block"><div class="gov-now">الحلف: <b>' + escapeHtml(a.name) + '</b>' +
      '<span class="gov-cost">' + digits(a.members) + ' دولة معاك</span></div>' +
      '<div class="gov-explain">' + escapeHtml(a.note) + '</div>' +
      (a.names && a.names.length ? '<div class="gov-explain">' + a.names.slice(0, 8).map(escapeHtml).join(' · ') +
        (a.names.length > 8 ? ' · وغيرهم' : '') + '</div>' : '') +
      '</div>';
  }

  // a peace offer waiting for the player's answer
  function peaceOfferBlock(player) {
    var o = player.peaceOffer;
    if (!o) return '';
    return '<div class="gov-block demand"><div class="gov-now">' + escapeHtml(o.nameArabic) +
      ' بتعرض سلام<span class="gov-cost">' + (o.daysLeft > 0 ? 'باقي ' + digits(o.daysLeft) + ' يوم' : '') + '</span></div>' +
      '<div class="gov-explain">' + escapeHtml(o.terms) + '</div>' +
      '<div class="gov-row"><div class="gov-titles"><span class="gov-name">قرارك</span></div>' +
      '<button class="btn small" data-peace="accept">اقبل السلام</button>' +
      '<button class="btn small warning" data-peace="refuse">كمّل الحرب</button></div></div>';
  }

  // a machine nation's demand for submission: the terms, the price of refusing, and the two answers
  function demandBlock(player) {
    var d = player.demand;
    if (!d) return '';
    return '<div class="gov-block demand"><div class="gov-now">' + escapeHtml(d.nameArabic) +
      ' بتطلب منك الخضوع<span class="gov-cost">' + digits(d.provinces) + ' ولاية</span></div>' +
      '<div class="gov-explain">' + escapeHtml(d.terms) + '</div>' +
      '<div class="gov-explain">' + escapeHtml(d.cost) + '</div>' +
      (d.daysLeft > 0 ? '<div class="gov-explain">باقي ' + digits(d.daysLeft) + ' يوم وبعدها الطلب بيسقط</div>' : '') +
      '<div class="gov-row"><div class="gov-titles"><span class="gov-name">قرارك</span></div>' +
      '<button class="btn small" data-demand="accept">اخضع</button>' +
      '<button class="btn small warning" data-demand="refuse">ارفض</button></div></div>';
  }

  // the nuclear programme: how far along it is, what it still needs, and the one line saying why it cannot move
  function nuclearBlock(player) {
    var n = player.nuclear;
    if (!n) return '';
    var pct = Math.max(0, Math.min(100, Math.round((n.progress / (n.readyAt || 100)) * 100)));
    var html = '<div class="gov-block"><div class="gov-now">' + 'البرنامج النووي' +
      (n.hasWarhead ? '<b> · قنبلة جاهزة</b>' : '') +
      '<span class="gov-cost">مصانع مدنية ' + digits(n.factories) + '/' + digits(n.requiredFactories) + '</span></div>';
    html += '<div class="build-bar"><span style="width:' + pct + '%"></span></div>';
    html += '<div class="gov-row"><div class="gov-titles">' +
      '<span class="gov-name">' + digits(n.progress) + ' من ' + digits(n.readyAt) + ' · الخطوة ' + digits(n.cost) + '</span>' +
      '<span class="gov-explain">' + n.effect + '</span></div>' +
      (n.hasWarhead ? '<span class="dip-chip ally">جاهزة</span>' :
        '<button class="btn small" data-nuclear="1"' + (n.canFund ? '' : ' disabled') +
        ' title="' + escapeHtml(n.hint) + '">موّل</button>') +
      '</div>';
    if (!n.canFund && !n.hasWarhead) html += '<div class="gov-explain">' + escapeHtml(n.hint) + '</div>';
    html += '</div>';
    return html;
  }

  // the cabinet: each post with the two numbers that decide whether it helps, and what it touches
  function ministryBlock(player) {
    var rows = player.ministers || [];
    if (!rows.length) return '';
    var cost = player.ministerCost || 0;
    var affordable = player.treasury >= cost;
    var html = '<div class="gov-block"><div class="gov-now">الوزرا<span class="gov-cost">تغيير الوزير بيكلّف ' +
      digits(cost) + '</span></div>';
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i];
      html += '<div class="gov-row"><div class="gov-titles">' +
        '<span class="gov-name">' + row.name + ' · كفاءة ' + digits(row.competence) + ' · ولاء ' + digits(row.loyalty) + '</span>' +
        '<span class="gov-explain">' + row.explain + '</span></div>' +
        '<button class="btn small" data-minister="' + row.portfolio + '"' + (affordable ? '' : ' disabled') +
        ' title="' + (affordable ? 'وزير جديد في ' + row.name : 'الخزينة مش كفاية') + '">غيّر</button></div>';
    }
    html += '</div>';
    return html;
  }

  function change(rate, period) {
    if (rate == null || rate === 0) return '';
    var sign = rate > 0 ? '+' : '−';
    return '<span class="rate ' + (rate > 0 ? 'up' : 'down') + '">' + sign + digits(Math.abs(rate)) + (period || '') + '</span>';
  }

  // the log drawer: readable lines from the simulation's own event log, newest first
  function showLog() {
    GS.call('log', { limit: 40 }).then(function (payload) {
      if (!payload || !payload.ok) { openSheet('Log', '<p class="muted">مش قادر أقرأ السجل.</p>'); return; }
      var items = payload.items || [];
      if (!items.length) { openSheet('Log', '<p class="muted">لسه مفيش حاجة حصلت في الحملة.</p>'); return; }
      var html = '';
      for (var i = 0; i < items.length; i++) {
        html += '<div class="feed-row"><span class="feed-text">' + items[i].text + '</span><span class="feed-date">' +
                items[i].when + '</span></div>';
      }
      openSheet('Log', html);
    });
  }

  // the side drawers are gone: everything that used to open in one now opens in the sheet or the bottom bar
  function openDrawer(id, side) { closeSheet(); }

  function closeDrawers() { closeSheet(); }

  // The bottom bar is the whole interaction: pick a province, and the four orders you can give it sit under the
  // map. "بناء" opens the six things worth building there; "تفاصيل" opens the sheet with the numbers. Nothing
  // hides behind a side drawer any more.
  var BUILD_SIX = [0, 1, 2, 3, 7, 6, 9];   // مزرعة، شبكة مياه، مصنع مدني، سوق، طرق، ثكنات، أسوار
  var BUILD_ICON = { 0: 'ic-farm', 1: 'ic-water', 2: 'ic-factory', 3: 'ic-market', 4: 'ic-market',
    5: 'ic-factory', 6: 'ic-barracks', 7: 'ic-road', 8: 'ic-road', 9: 'ic-walls', 10: 'ic-barracks' };
  var currentPanel = null;
  var buildOpen = false;
  var brushMode = false;
  var brushBuild = false;
  var brushDown = false;
  var brushSet = {};
  var brushLayer = null;

  function showPanel(payload) {
    if (!payload || !payload.ok || !payload.panel) return;
    var panel = payload.panel;
    currentPanel = panel;
    currentArmy = panel.army == null ? -1 : panel.army;
    mergeInto = -1;
    (panel.actions || []).forEach(function (action) { if (action.into != null) mergeInto = action.into; });
    if (brushMode) return;
    $('actionbar').classList.remove('hidden');
    setText('action-title', panel.title);
    if (panel.ownerTag) {
      $('action-flag').src = GS.flagUrl(panel.ownerTag);
      $('action-flag').style.visibility = 'visible';
    } else {
      $('action-flag').style.visibility = 'hidden';
    }
    setText('action-message', '');
    $('act-clear').classList.toggle('hidden', !(panel.selectionCount > 0));
    setActionRow(buildOpen ? 'build' : 'main');
    renderBuildStrip();
  }

  function setActionRow(which) {
    buildOpen = which === 'build';
    $('action-main').classList.toggle('hidden', buildOpen);
    $('action-build').classList.toggle('hidden', !buildOpen);
    $('act-select').classList.toggle('hidden', buildOpen);
  }

  function buildItems() {
    return (currentPanel && currentPanel.build) || [];
  }

  // one order, applied to the single province on screen or to every province in the selection
  function orderBuild(item) {
    if (!item) return;
    var selected = (currentPanel && currentPanel.selectionCount) || 0;
    var batch = selected > 1 && item.kind !== -1;
    var method = item.kind === -1 ? 'fort' : (batch ? 'batchbuild' : 'build');
    var args = item.kind === -1 ? { province: selectedProvince }
      : (batch ? { kind: item.kind } : { province: selectedProvince, kind: item.kind });
    GS.call(method, args).then(function (payload) {
      if (payload.state) { state = payload.state; refresh(); }
      if (payload.message) setText('action-message', payload.message);
      return GS.call('selectprovince', { id: selectedProvince });
    }).then(function (next) { if (next && next.panel) showPanel(next); });
  }

  function renderBuildStrip() {
    var strip = $('action-build');
    strip.innerHTML = '';
    var items = buildItems();
    var shown = [];
    for (var i = 0; i < items.length; i++) if (BUILD_SIX.indexOf(items[i].kind) >= 0) shown.push(items[i]);
    if (!shown.length) shown = items.slice(0, 6);
    for (var j = 0; j < shown.length; j++) strip.appendChild(buildTile(shown[j]));
    var more = document.createElement('button');
    more.className = 'btn act tile';
    more.innerHTML = '<svg class="ic"><use href="#ic-more"/></svg>';
    more.onclick = function () { showAllBuildings(); };
    strip.appendChild(more);
    var back = document.createElement('button');
    back.className = 'btn act tile back';
    back.innerHTML = '<svg class="ic"><use href="#' + (brushBuild ? 'ic-ok' : 'ic-back') + '"/></svg>';
    back.onclick = function () {
      if (brushBuild) { brushBuild = false; stopBrush(); return; }
      setActionRow('main');
    };
    strip.appendChild(back);
  }

  function buildTile(item) {
    var tile = document.createElement('button');
    tile.className = 'btn act tile' + (item.enabled ? '' : ' off') + (item.built ? ' done' : '');
    tile.disabled = !item.enabled;
    var selected = (currentPanel && currentPanel.selectionCount) || 0;
    tile.innerHTML = '<svg class="ic"><use href="#' + (BUILD_ICON[item.kind] || 'ic-build') + '"/></svg><b>' +
      digits(item.cost) + '</b>' +
      (selected > 1 && item.kind !== -1 ? '<span>' + digits(selected) + '</span>' : '');
    tile.title = item.effect + (item.enabled ? '' : ' · ' + item.hint);
    tile.onclick = function () { orderBuild(item); };
    return tile;
  }

  function showAllBuildings() {
    var html = '';
    var groups = {};
    var order = [];
    buildItems().forEach(function (item) {
      var key = item.categoryName || 'غيرها';
      if (!groups[key]) { groups[key] = []; order.push(key); }
      groups[key].push(item);
    });
    order.forEach(function (key) {
      html += '<h4>' + key + '</h4>';
      groups[key].forEach(function (item) {
        html += '<div class="item"><div class="row"><span>' + item.label + '</span><span>' + digits(item.cost) +
          ' · ' + digits(item.months) + ' شهر</span></div><div class="muted">' + item.effect +
          (item.enabled ? '' : ' · ' + item.hint) + '</div>' +
          '<button class="btn small" data-build="' + item.kind + '"' + (item.enabled ? '' : ' disabled') + '>ابنِ</button></div>';
      });
    });
    openSheet('إيه اللي ممكن تتبني هنا؟', html);
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-build]'), function (button) {
      button.onclick = function () {
        var kind = parseInt(button.getAttribute('data-build'), 10);
        var item = null;
        buildItems().forEach(function (candidate) { if (candidate.kind === kind) item = candidate; });
        closeSheet();
        orderBuild(item);
      };
    });
  }

  function showDetails() {
    var panel = currentPanel;
    if (!panel) return;
    var html = '';
    (panel.lines || []).forEach(function (line) { html += '<div class="row"><span>' + line + '</span></div>'; });
    var selected = panel.selectionCount || 0;
    if (selected > 0) html += '<p class="muted">التحديد: ' + digits(selected) + ' ولاية — الأمر بيتنفذ على كلهم.</p>';
    openSheet(panel.title, html);
  }

  // the brush: everything on screen goes away, the finger paints provinces, and the order lands on all of them
  function startBrush() {
    brushMode = true;
    brushBuild = false;
    brushSet = {};
    lastInked = -1;
    brushLayer = null;
    brushDown = false;
    $('actionbar').classList.add('hidden');
    $('hud').classList.add('hidden');
    $('bottom').classList.add('hidden');
    $('hud-war').classList.add('hidden');
    $('brushbar').classList.remove('hidden');
    updateBrushCount();
    draw();
  }

  var brushWrong = false;

  function updateBrushCount() {
    var count = 0;
    for (var key in brushSet) if (brushSet.hasOwnProperty(key)) count++;
    setText('brush-count', digits(count));
  }

  // the brush only ever paints your own provinces: the owner byte comes from the engine's own owner map, not
  // from the era map, so a province you took this morning counts as yours and one you lost does not
  function myNationId() {
    if (!map || !state || !state.player) return -1;
    for (var i = 0; i < map.nations.length; i++) if (map.nations[i].tag === state.player.tag) return map.nations[i].id;
    return -1;
  }

  function ensureBrushLayer() {
    if (brushLayer) return brushLayer;
    brushLayer = document.createElement('canvas');
    brushLayer.width = renderer.width;
    brushLayer.height = renderer.height;
    return brushLayer;
  }

  // inking one province costs one path fill on the brush layer, and the frame after it is a single composite
  function inkProvince(id, on) {
    var layer = ensureBrushLayer();
    var ctx2 = layer.getContext('2d');
    var province = map.provinces[id];
    if (!province) return;
    ctx2.save();
    ctx2.globalCompositeOperation = on ? 'source-over' : 'destination-out';
    renderer.path(ctx2, province, layer.width, layer.height);
    ctx2.fillStyle = on ? 'rgba(226, 178, 95, 0.55)' : '#000';
    ctx2.fill();
    if (on) {
      ctx2.lineWidth = 1.4;
      ctx2.strokeStyle = 'rgba(244, 238, 226, 0.85)';
      ctx2.stroke();
    }
    ctx2.restore();
  }

  function paintAt(clientX, clientY) {
    if (!renderer || !state || !state.owners) return;
    var rect = canvas.getBoundingClientRect();
    var worldX = (clientX - rect.left - view.x) / view.scale;
    var worldY = (clientY - rect.top - view.y) / view.scale;
    var id = renderer.pick(worldX, worldY);
    if (id < 0) return;
    var owners = ownersFromBase64(state.owners);
    var mine = myNationId();
    window.__paintDebug = { id: id, mine: mine, owner: owners[id], tag: state.player.tag };
    if (mine < 0 || owners[id] !== mine) {
      setText('brush-count', '٠');
      brushWrong = true;
      return;
    }
    if (lastInked === id) return;
    lastInked = id;
    // painting over a province you already inked takes it back out
    var on = !brushSet[id];
    if (on) brushSet[id] = true; else delete brushSet[id];
    inkProvince(id, on);
    brushWrong = false;
    updateBrushCount();
    draw();
  }

  var lastInked = -1;

  function confirmBrush() {
    var ids = [];
    for (var key in brushSet) if (brushSet.hasOwnProperty(key)) ids.push(parseInt(key, 10));
    if (!ids.length) { stopBrush(); return; }
    GS.call('selectset', { ids: ids }).then(function (payload) {
      if (payload && payload.state) { state = payload.state; refresh(); }
      return GS.call('selectprovince', { id: ids[ids.length - 1] });
    }).then(function (payload) {
      brushBuild = true;
      $('brushbar').classList.add('hidden');
      $('hud').classList.remove('hidden');
      $('bottom').classList.remove('hidden');
      $('hud-war').classList.remove('hidden');
      $('actionbar').classList.remove('hidden');
      if (payload && payload.panel) {
        currentPanel = payload.panel;
        currentArmy = -1;
        setText('action-title', 'بناء في ' + digits(ids.length) + ' ولاية');
        $('action-flag').style.visibility = 'hidden';
        setActionRow('build');
        renderBuildStrip();
      }
      draw();
    });
  }

  function stopBrush() {
    window.__stopStack = new Error().stack;
    brushMode = false;
    brushBuild = false;
    brushDown = false;
    brushSet = {};
    $('brushbar').classList.add('hidden');
    $('hud').classList.remove('hidden');
    $('bottom').classList.remove('hidden');
    $('hud-war').classList.remove('hidden');
    $('actionbar').classList.remove('hidden');
    setActionRow('main');
    draw();
  }

  function runAction(action) {
    var args = {};
    if (action.id === 'recruit') args = { province: selectedProvince };
    if (action.id === 'nukestrike') args = { province: selectedProvince };
    if (action.id === 'peacecede') args = { tag: currentPanelOwner, province: selectedProvince };
    if (action.id === 'merge') args = { army: currentArmy, into: mergeInto };
    if (action.id === 'disband') args = { army: currentArmy };
    if (action.id === 'tanks' || action.id === 'planes') args = { army: currentArmy };
    if (action.id === 'war' || action.id === 'peace' || action.id === 'alliance' || action.id === 'spy') {
      args = { tag: currentPanelOwner || (state.player && state.player.tag) };
    }
    if (action.id === 'move') { openSheet('Move an army', '<p class="muted">Pick an army on the map first.</p>'); return; }
    GS.call(action.id, args).then(function (payload) {
      if (payload.state) { state = payload.state; refresh(); }
      if (payload.message) setText('action-message', payload.message);
      if (selectedProvince >= 0) return GS.call('selectprovince', { id: selectedProvince });
    }).then(function (panel) { if (panel) showPanel(panel); });
  }

  var currentPanelOwner = null;
  var currentArmy = -1;
  var mergeInto = -1;

  // a province panel is a zoomed state: the map goes to 2.2x on that province and slides out from under
  // the drawer, so the border the panel is about is still on screen
  function focusProvince(id) {
    var province = map.provinces[id];
    if (!province) return;
    var rect = canvas.getBoundingClientRect();
    var target = Math.min(Math.max(fitScale * PROVINCE_ZOOM, MIN_SCALE), MAX_SCALE);
    if (view.scale >= target * 0.95) return;
    var point = renderer.project(province.cx, province.cy, renderer.width, renderer.height);
    view.scale = target;
    view.x = rect.width / 2 - point[0] * target - DRAWER_SHIFT;
    view.y = rect.height / 2 - point[1] * target;
    draw();
  }

  function selectProvince(id) {
    selectedProvince = id;
    focusProvince(id);
    GS.call('selectprovince', { id: id }).then(function (payload) {
      if (!payload.ok) return;
      currentPanelOwner = payload.panel.ownerTag;
      showPanel(payload);
      refresh();
    });
  }

  var pointers = {};
  var pinch = null;
  // box selection: with the mode on, a drag picks provinces instead of panning the map
  var selectMode = false;
  var boxDrag = null;
  var lastTap = { time: 0, x: 0, y: 0 };

  function pointerCount() {
    var count = 0;
    for (var id in pointers) if (pointers.hasOwnProperty(id)) count++;
    return count;
  }

  function pinchState() {
    var ids = [];
    for (var id in pointers) if (pointers.hasOwnProperty(id)) ids.push(id);
    if (ids.length < 2) return null;
    var a = pointers[ids[0]], b = pointers[ids[1]];
    var dx = a.x - b.x, dy = a.y - b.y;
    return {
      distance: Math.max(1, Math.sqrt(dx * dx + dy * dy)),
      midX: (a.x + b.x) / 2,
      midY: (a.y + b.y) / 2,
      scale: view.scale,
      viewX: view.x,
      viewY: view.y
    };
  }

  function onPointerDown(event) {
    markInteraction();
    if (brushMode) { brushDown = true; paintAt(event.clientX, event.clientY); return; }
    pointers[event.pointerId] = { x: event.clientX, y: event.clientY };
    try { canvas.setPointerCapture(event.pointerId); } catch (error) { /* synthetic pointers have no capture */ }
    if (pointerCount() >= 2) {
      drag = null;
      pinch = pinchState();
      return;
    }
    if (selectMode) {
      var rect = canvas.getBoundingClientRect();
      boxDrag = { x: event.clientX - rect.left, y: event.clientY - rect.top,
        curX: event.clientX - rect.left, curY: event.clientY - rect.top, moved: false };
      drag = null;
      return;
    }
    drag = { x: event.clientX, y: event.clientY, moved: false, viewX: view.x, viewY: view.y };
  }

  var drag = null;

  function onPointerMove(event) {
    markInteraction();
    if (brushMode) { if (brushDown) paintAt(event.clientX, event.clientY); return; }
    if (pointers[event.pointerId]) { pointers[event.pointerId].x = event.clientX; pointers[event.pointerId].y = event.clientY; }

    if (pinch && pointerCount() >= 2) {
      var current = pinchState();
      if (!current) return;
      var rect = canvas.getBoundingClientRect();
      var next = Math.min(Math.max(pinch.scale * (current.distance / pinch.distance), MIN_SCALE), MAX_SCALE);
      var ratio = next / pinch.scale;
      var anchorX = pinch.midX - rect.left;
      var anchorY = pinch.midY - rect.top;
      view.scale = next;
      view.x = anchorX - (anchorX - pinch.viewX) * ratio + (current.midX - pinch.midX);
      view.y = anchorY - (anchorY - pinch.viewY) * ratio + (current.midY - pinch.midY);
      draw();
      return;
    }

    if (boxDrag) {
      var boxRect = canvas.getBoundingClientRect();
      boxDrag.curX = event.clientX - boxRect.left;
      boxDrag.curY = event.clientY - boxRect.top;
      if (Math.abs(boxDrag.curX - boxDrag.x) + Math.abs(boxDrag.curY - boxDrag.y) > 6) boxDrag.moved = true;
      draw();
      return;
    }

    if (!drag) return;
    var dx = event.clientX - drag.x, dy = event.clientY - drag.y;
    if (Math.abs(dx) + Math.abs(dy) > 6) drag.moved = true;
    view.x = drag.viewX + dx;
    view.y = drag.viewY + dy;
    draw();
  }

  function onPointerUp(event) {
    if (brushMode) { brushDown = false; return; }
    delete pointers[event.pointerId];
    if (pointerCount() >= 2) {
      // three fingers down to two: re-measure, so the remaining pair does not jump
      pinch = pinchState();
      return;
    }
    pinch = null;
    if (pointerCount() === 1) {
      // one finger left after a pinch keeps panning the map where that finger is, without lifting it first
      for (var id in pointers) {
        if (!pointers.hasOwnProperty(id)) continue;
        drag = { x: pointers[id].x, y: pointers[id].y, moved: true, viewX: view.x, viewY: view.y };
        break;
      }
      return;
    }

    if (boxDrag) {
      var box = boxDrag;
      boxDrag = null;
      if (!box.moved) { draw(); return; }
      applyBoxSelection(box);
      return;
    }

    if (!drag) return;
    var moved = drag.moved;
    drag = null;
    if (moved) return;

    var now = Date.now();
    var isDoubleTap = (now - lastTap.time) < 320 &&
      Math.abs(event.clientX - lastTap.x) < 40 && Math.abs(event.clientY - lastTap.y) < 40;
    lastTap = { time: now, x: event.clientX, y: event.clientY };

    var rect = canvas.getBoundingClientRect();
    if (isDoubleTap) {
      if (view.scale >= MAX_SCALE * 0.55) fitToScreen();
      else zoomAt(event.clientX - rect.left, event.clientY - rect.top, 2.0);
      lastTap.time = 0;
      return;
    }

    var worldX = (event.clientX - rect.left - view.x) / view.scale;
    var worldY = (event.clientY - rect.top - view.y) / view.scale;
    var id = renderer.pick(worldX, worldY);
    if (id >= 0) selectProvince(id);
  }

  function fitToScreen() {
    if (!renderer) return;
    var rect = canvas.getBoundingClientRect();
    var scale = Math.min(rect.width / renderer.width, rect.height / renderer.height);
    fitScale = scale;
    MIN_SCALE = scale * 0.95;   // the whole world is the floor, whatever the screen size
    view.scale = Math.min(Math.max(scale, MIN_SCALE), MAX_SCALE);
    view.x = (rect.width - renderer.width * view.scale) / 2;
    view.y = (rect.height - renderer.height * view.scale) / 2;
    draw();
  }

  var viewAnim = null;

  // one animation loop for the map: scale and position ease together, and every frame is a normal draw
  function animateView(toScale, toX, toY, ms) {
    if (viewAnim) global.cancelAnimationFrame(viewAnim.frame);
    var from = { scale: view.scale, x: view.x, y: view.y };
    var start = 0;
    var step = function (now) {
      if (!start) start = now;
      var t = Math.min(1, (now - start) / Math.max(1, ms));
      var eased = 1 - Math.pow(1 - t, 3);
      view.scale = from.scale + (toScale - from.scale) * eased;
      view.x = from.x + (toX - from.x) * eased;
      view.y = from.y + (toY - from.y) * eased;
      draw();
      if (t < 1) viewAnim.frame = global.requestAnimationFrame(step);
      else viewAnim = null;
    };
    viewAnim = { frame: global.requestAnimationFrame(step) };
  }

  function zoomAt(x, y, factor) {
    markInteraction();
    var next = Math.min(Math.max(view.scale * factor, MIN_SCALE), MAX_SCALE);
    var ratio = next / view.scale;
    view.x = x - (x - view.x) * ratio;
    view.y = y - (y - view.y) * ratio;
    view.scale = next;
    draw();
  }

  function setRunning(next) {
    running = next;
    // the engine's own clock flag is what the simulation and the auto-pause read, so it is told as well
    GS.call(next ? 'resume' : 'pause', {}).then(function (payload) {
      if (payload && payload.state) { state = payload.state; refresh(); }
    });
    if (clockTimer) { clearInterval(clockTimer); clockTimer = null; }
    if (running) {
      clockTimer = setInterval(function () {
        // never step the simulation inside a gesture: the bridge call runs on the same thread as the touch
        if (interacting > 0) return;
        GS.call('tick', { ticks: 1 }).then(function (payload) {
          if (payload.state) { state = payload.state; refresh(); }
        });
      }, SPEED_MS[speed] || 900);
    }
    setText('clock-button', running ? 'إيقاف' : 'تشغيل');
  }

  function simpleCall(method, args) {
    GS.call(method, args).then(function (payload) {
      if (payload && payload.state) { state = payload.state; refresh(); }
      if (payload && payload.message) setText('action-message', payload.message);
      closeSheet();
    });
  }

  function openDiplomacy() {
    GS.call('diplomacy', {}).then(showDiplomacy);
  }

  function showDiplomacy(payload) {
    if (!payload || !payload.ok) return openSheet('الدبلوماسية', '<p class="muted">مش قادر أقرأ الدبلوماسية.</p>');
    var rows = payload.rows || [];
    if (!rows.length) { openSheet('الدبلوماسية', '<p class="muted">مفيش دولة جنبك تتعامل معاها.</p>'); return; }
    // wars first, then allies, then the rest: the sort carries what the portrait version used section headers for
    rows.sort(function (a, b) {
      // wars first, then your own subjects (they are yours to order), then allies, then everyone else
      var rank = function (row) { return row.atWar ? 0 : (row.subject ? 1 : (row.ally ? 2 : 3)); };
      if (rank(a) !== rank(b)) return rank(a) - rank(b);
      return b.grievance - a.grievance;
    });
    var html = '<table class="dip-table"><thead><tr>' +
      '<th>الدولة</th><th>الولايات</th><th>غضب</th><th>العلاقة</th>' +
      '</tr></thead><tbody>';
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i];
      var tone = row.atWar ? '#A8442F' : (row.ally ? '#D9A33C' : 'rgba(56,52,42,0.45)');
      var pct = Math.max(0, Math.min(100, Math.round((row.grievance / 255) * 100)));
      html += '<tr data-dip="' + i + '">' +
        '<td class="name">' + row.nameArabic +
          (row.overlordName && row.subject !== 0 && row.tag !== (state.player && state.player.tag)
            ? '<span class="dip-under">تحت ' + escapeHtml(row.overlordName) + '</span>' : '') + '</td>' +
        '<td>' + digits(row.provinces) + '</td>' +
        '<td><div class="dip-grievance"><span class="dip-track"><span style="width:' + pct + '%;background:' + tone +
          '"></span></span><span class="num">' + digits(row.grievance) + '</span></div></td>' +
        '<td><span class="dip-chip ' + (row.sameAlliance ? 'ally' : (row.subject === 1 ? 'ally' : (row.subject === 2 ? 'ally' : (row.atWar ? 'war' : (row.ally ? 'ally' : 'neutral'))))) + '">' +
          (row.sameAlliance ? escapeHtml(row.allianceName || 'حليف') : (row.subject === 1 ? 'تابعة لك' : (row.subject === 2 ? 'محمية لك' : (row.atWar ? 'حرب' : (row.ally ? 'تحالف' : 'محايد'))))) + '</span></td>' +
        '</tr>';
      html += '<tr><td colspan="4"><div class="dip-actions">';
      for (var a = 0; a < (row.actions || []).length; a++) {
        var action = row.actions[a];
        html += '<button class="btn small" data-tag="' + row.tag + '" data-action="' + action.id + '"' +
          (action.enabled ? '' : ' disabled') + ' title="' + escapeHtml(action.hint) + '">' +
          escapeHtml(action.label) + '</button>';
      }
      html += '</div></td></tr>';
    }
    html += '</tbody></table>';
    openSheet('الدبلوماسية · ' + digits(rows.length) + ' دولة', html);
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-tag]'), function (button) {
      button.onclick = function () {
        GS.call(button.getAttribute('data-action'), { tag: button.getAttribute('data-tag') }).then(function (response) {
          if (response && response.state) { state = response.state; refresh(); }
          return GS.call('diplomacy', {});
        }).then(showDiplomacy);
      };
    });
  }

  function selectionCall(method, args) {
    GS.call(method, args).then(function (payload) {
      if (payload && payload.state) { state = payload.state; refresh(); }
      return GS.call('selectprovince', { id: selectedProvince });
    }).then(function (next) { if (next && next.panel) showPanel(next); });
  }

  // Turn a screen rectangle into provinces: a province joins when its centre falls inside it. Only provinces the
  // player controls can be picked, so the same rule the engine enforces is applied before the orders go out.
  function applyBoxSelection(box) {
    var left = Math.min(box.x, box.curX), right = Math.max(box.x, box.curX);
    var top = Math.min(box.y, box.curY), bottom = Math.max(box.y, box.curY);
    var provinces = map.provinces;
    // only provinces the player actually holds can join: the engine refuses the rest, so they are filtered here
    var myNation = -1;
    if (state && state.armies) {
      for (var a = 0; a < state.armies.length; a++) if (state.armies[a].mine) { myNation = state.armies[a].nation; break; }
    }
    var owners = state && state.owners ? ownersFromBase64(state.owners) : null;
    var picked = [];
    for (var i = 0; i < provinces.length; i++) {
      var province = provinces[i];
      if (province.cx == null || province.cy == null) continue;
      var point = renderer.project(province.cx, province.cy, renderer.width, renderer.height);
      var x = view.x + point[0] * view.scale;
      var y = view.y + point[1] * view.scale;
      if (x < left || x > right || y < top || y > bottom) continue;
      if (owners && myNation >= 0 && owners[i] !== myNation) continue;
      picked.push(i);
      if (picked.length >= 80) break;
    }
    if (!picked.length) {
      setText('action-message', 'مفيش ولايات في المستطيل ده');
      draw();
      return;
    }
    var chain = Promise.resolve();
    picked.forEach(function (id) {
      chain = chain.then(function () { return GS.call('selecttoggle', { province: id }); });
    });
    chain.then(function (last) {
      if (last && last.state) { state = last.state; refresh(); }
      // say how many provinces the rectangle covered: that number comes from the geometry, not from the bridge
      setText('action-message', 'المستطيل غطّى ' + digits(picked.length) + ' ولاية');
    });
  }

  // the console: every cheat takes a number he types himself, with the ceiling and the hint next to it.
  // Only in a world that was started with cheats on, and it says so plainly when it is not.
  function showConsole() {
    if (!state || !state.cheatsEnabled) {
      openSheet('الكونسول', '<p class="muted">العالم ده بدأ من غير غش، فالكونسول مقفول. ابدأ عالم جديد وفعّل «ابدأ بالغش متاح».</p>');
      return;
    }
    var html = '<p class="muted">اكتب الرقم اللي انت عايزه ودوس تأكيد. التغيير بيتسجل في اللوج.</p>';
    (state.cheats || []).forEach(function (cheat) {
      html += '<div class="cheat-row">' +
        '<label class="cheat-label" for="cheat-' + cheat.which + '">' + escapeHtml(cheat.label) + '</label>' +
        '<input id="cheat-' + cheat.which + '" class="cheat-input" type="number" inputmode="numeric" min="0" max="' +
          cheat.max + '" placeholder="' + escapeHtml(cheat.hint) + '" value="">' +
        '<button class="btn small" data-cheat="' + cheat.which + '">تأكيد</button>' +
        '</div>';
    });
    openSheet('الكونسول', html);
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('button[data-cheat]'), function (button) {
      button.onclick = function () {
        var which = parseInt(button.getAttribute('data-cheat'), 10);
        var field = document.getElementById('cheat-' + which);
        var value = field ? parseInt(field.value, 10) : NaN;
        if (!field || field.value === '' || isNaN(value)) {
          setText('action-message', 'اكتب الرقم الأول');
          if (field) field.focus();
          return;
        }
        GS.call('cheat', { which: which, value: value }).then(function (payload) {
          if (payload && payload.state) { state = payload.state; refresh(); }
          if (payload && payload.message) setText('action-message', payload.message);
          showConsole();
        });
      };
    });
  }

  function openSheet(title, html) {
    setText('sheet-title', title);
    setHtml('sheet-body', html);
    $('sheet').classList.remove('hidden');
  }

  function closeSheet() { $('sheet').classList.add('hidden'); }

  function menu() {
    var rows = [
      { id: 'diplomacy', label: 'Diplomacy' },
      { id: 'orgs', label: 'International Organizations' },
      { id: 'debts', label: 'Debt' },
      { id: 'catchup', label: 'While you were away' },
      { id: 'why', label: 'Why did they attack me?' },
      { id: 'book', label: 'Campaign book' },
      { id: 'score', label: 'Campaign score' },
      { id: 'save', label: 'Save campaign' }
    ];
    var player = state && state.player;
    if (player) {
      rows.push({ id: 'tax', label: 'الضرائب: ' + digits(player.taxRate == null ? 40 : player.taxRate) + '٪' });
      rows.push({ id: 'autobuild', label: 'بناء تلقائي: ' + (player.autoBuild ? 'شغال' : 'مقفول') });
      // the console only exists in a world that was started with it, and the menu says so either way
      rows.push({ id: 'console', label: state.cheatsEnabled ? 'الكونسول (غش)' : 'الكونسول: مقفول' });
      rows.push({ id: 'autoarmy', label: 'تجنيد تلقائي: ' + (player.autoArmy ? 'شغال' : 'مقفول') });
      rows.push({ id: 'reserveup', label: 'احتياطي الخزينة: ' + digits(player.autoBuildReserve) + ' (+١٠)' });
      rows.push({ id: 'reservedown', label: 'احتياطي الخزينة: ' + digits(player.autoBuildReserve) + ' (−١٠)' });
    }
    var html = '';
    rows.forEach(function (row, index) {
      html += '<div class="row" data-menu="' + row.id + '"><span>' + row.label + '</span><span>›</span></div>';
    });
    openSheet('Menu', html);
    Array.prototype.forEach.call($('sheet-body').querySelectorAll('[data-menu]'), function (element) {
      element.onclick = function () { menuAction(element.getAttribute('data-menu')); };
    });
  }

  function menuAction(id) {
    var player = state && state.player;
    if (id === 'orgs') { showOrganizations(); return; }
    if (id === 'debts') { showDebts(); return; }
    if (id === 'autobuild') return simpleCall('automation', { which: 1 });
    if (id === 'console') return showConsole();
    if (id === 'autoarmy') return simpleCall('automation', { which: 2 });
    if (id === 'tax') {
      var next = player && player.taxRate != null ? (player.taxRate % 60) + 10 : 40;
      return simpleCall('tax', { rate: next });
    }
    if (id === 'reserveup') return simpleCall('reserve', { amount: (player ? player.autoBuildReserve : 60) + 10 });
    if (id === 'reservedown') return simpleCall('reserve', { amount: (player ? player.autoBuildReserve : 60) - 10 });
    if (id === 'diplomacy') return GS.call('diplomacy', {}).then(showDiplomacy);
    GS.call(id, {}).then(function (payload) {
      if (id === 'catchup') return showCatchUp(payload);
      if (id === 'why') return showWhy(payload);
      if (id === 'book') return openSheet('كتاب الحملة', '<div style="white-space:pre-wrap">' + escapeHtml(payload.text) + '</div>');
      if (id === 'score') return showScore(payload);
      if (id === 'save') return openSheet('حفظ', '<p>' + (payload.message || 'اتحفظت') + '</p>');
      openSheet('—', '<p class="muted">—</p>');
    });
  }

  function showWhy(payload) {
    var why = payload.why || {};
    var html = '';
    if (why.empty) {
      html = '<p class="muted">' + (why.lines || [''])[0] + '</p>';
    } else {
      html += '<p>' + escapeHtml(why.summary || '') + '</p>';
      html += '<div class="row"><span>القرار</span><span>' + escapeHtml(why.action) + ' · ' + escapeHtml(why.date) + '</span></div>';
      html += '<div class="row"><span>النتيجة</span><span>' + escapeHtml(why.score) + '</span></div>';
      if (why.weights) {
        html += '<h4>الأوزان</h4>';
        html += '<div class="row"><span>عدوانية</span><span>' + number(why.weights.aggression, 2) + '</span></div>';
        html += '<div class="row"><span>حذر</span><span>' + number(why.weights.caution, 2) + '</span></div>';
        html += '<div class="row"><span>تجارة</span><span>' + number(why.weights.trade, 2) + '</span></div>';
        html += '<div class="row"><span>انتقام</span><span>' + number(why.weights.revenge, 2) + '</span></div>';
      }
      if (why.factors && why.factors.length) {
        html += '<h4>العوامل</h4>';
        why.factors.forEach(function (factor) {
          html += '<div class="row"><span>' + escapeHtml(factor.label) + '</span><span>' + number(factor.points, 1) + '</span></div>';
        });
      }
      if (why.alternatives && why.alternatives.length) {
        html += '<h4>البدائل</h4>';
        why.alternatives.forEach(function (alternative) {
          html += '<div class="row"><span>' + escapeHtml(alternative.label) + '</span><span>' + number(alternative.score, 1) + '</span></div>';
        });
      }
      if (why.counterfactuals && why.counterfactuals.length) {
        html += '<h4>لو كان اختلف إيه</h4>';
        why.counterfactuals.forEach(function (line) {
          html += '<div class="item">' + escapeHtml(line) + '</div>';
        });
      }
    }
    openSheet('ليه هجم عليّ؟', html);
  }

  function showCatchUp(payload) {
    var report = payload.report || {};
    var html = '<div class="row"><span>من</span><span>' + escapeHtml(report.fromDate) + '</span></div>';
    html += '<div class="row"><span>إلى</span><span>' + escapeHtml(report.toDate) + '</span></div>';
    html += '<div class="row"><span>حروب</span><span>' + digits(report.wars) + '</span></div>';
    html += '<div class="row"><span>ولايات اتاخدت</span><span>' + digits(report.provinces) + '</span></div>';
    html += '<div class="row"><span>معارك</span><span>' + digits(report.battles) + '</span></div>';
    html += '<div class="row"><span>عهود اتخرقت</span><span>' + digits(report.treaties) + '</span></div>';
    if (report.items && report.items.length) {
      html += '<h4>اللي حصل</h4>';
      report.items.forEach(function (item) {
        html += '<div class="item">' + escapeHtml(item.when) + ' · ' + escapeHtml(item.text) + '</div>';
      });
    } else {
      html += '<p class="muted">مفيش حاجة كبيرة حصلت وانت بعيد.</p>';
    }
    openSheet('تقرير الغياب', html);
  }

  function showScore(payload) {
    var html = '';
    (payload.rows || []).forEach(function (row) {
      html += '<div class="row"><span>' + escapeHtml(row.label) + '</span><span>' + escapeHtml(row.value) + '</span></div>';
    });
    openSheet(payload.title || 'حساب الحملة', html);
  }

  function escapeHtml(text) {
    return String(text == null ? '' : text).replace(/[&<>"']/g, function (character) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[character];
    });
  }

  global.addEventListener('DOMContentLoaded', function () {
    $('clock-button').onclick = function () { setRunning(!running); };
    $('speed-button').onclick = function () {
      speed = speed % 5 + 1;
      GS.call('speed', { speed: speed }).then(function (payload) {
        if (payload && payload.state) { state = payload.state; refresh(); }
      });
      setText('speed-button', 'سرعة ' + digits(speed));
      if (running) setRunning(true);
    };
    if ($('menu-button')) $('menu-button').onclick = menu;   // the القائمة tab is the only entry point now
    $('hud-help').onclick = showLegend;
    $('tab-menu').onclick = function () { setTab('tab-menu'); menu(); };
    Array.prototype.forEach.call(document.querySelectorAll('.drawer-close'), function (button) {
      button.onclick = closeDrawers;
    });
    $('sheet-close').onclick = closeSheet;
    $('sheet').onclick = function (event) { if (event.target === $('sheet')) closeSheet(); };
    $('create-world').onclick = function () {
      openSheet('عالم مشترك', '<p class="muted">العالم المشترك بيدور على سيرفر بتشغله انت. التفاصيل في الريبو.</p>');
    };
    boot();
  });

  // hooks the screenshot harness drives
  global.GSApp = {
    view: function () { return { scale: view.scale, x: view.x, y: view.y }; },
    fit: fitToScreen,
    zoom: zoomAt,
    chooseNation: startGame,
    era: function () { return era; },
    selectProvince: selectProvince,
    brushState: function () { return { on: brushMode, count: Object.keys(brushSet).length }; },
    selectArmy: function (id) { GS.call('selectarmy', { id: id }).then(showPanel); },
    openMenu: menu,
    openPanel: menuAction,
    state: function () { return state; },
    map: function () { return map; },
    renderer: function () { return renderer; },
    screenOf: function (lon, lat) {
      var point = renderer.project(lon, lat, renderer.width, renderer.height);
      return [view.x + point[0] * view.scale, view.y + point[1] * view.scale];
    }
  };
})(window);
