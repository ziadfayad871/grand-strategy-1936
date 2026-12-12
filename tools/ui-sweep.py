"""Every screen in both worlds: a dead control, an empty cell, or a Latin string.

The inventory next door answers "is anything English". This one answers the other two questions the phone
asks: is there a control on this screen that does nothing when a finger lands on it, and is there a cell
drawn with no value in it.

Run from the repo root:  python3 tools/ui-sweep.py
"""
import json
import os
import re
import sys

from playwright.sync_api import sync_playwright

LATIN = re.compile(r'[A-Za-z]')
ROOT = os.getcwd()
BRAND = {'IMPERIUM'}

SETTINGS = ("localStorage.setItem('gs.settings', JSON.stringify("
            "{difficulty:1,era:'2026',cheats:%s,lang:'ar',speed:2,size:'m'}))")

# a control is alive when something is bound to it: its own onclick, a delegated attribute the page reads,
# or an id the page wires by name. Everything else is a candidate dead button.
SCAN = """() => {
  const out = {dead: [], empty: [], latin: []};
  const visible = (n) => {
    if (!n || n.nodeType !== 1) return false;
    const cs = getComputedStyle(n);
    if (cs.display === 'none' || cs.visibility === 'hidden' || cs.opacity === '0') return false;
    const r = n.getBoundingClientRect();
    return r.width > 1 && r.height > 1;
  };
  const label = (n) => (n.innerText || n.textContent || '').trim().replace(/\\s+/g, ' ').slice(0, 40);

  // dead controls: a visible button with nothing bound to it
  for (const b of document.querySelectorAll('button, [role=button]')) {
    if (!visible(b)) continue;
    const delegated = b.hasAttribute('data-stab') || b.hasAttribute('data-ptab') || b.hasAttribute('data-menu') || b.hasAttribute('data-rail')
      || b.hasAttribute('data-tech-node') || b.hasAttribute('data-tech-cat') || b.hasAttribute('data-gen')
      || b.hasAttribute('data-verb') || b.hasAttribute('data-act') || b.hasAttribute('data-i18n');
    const id = b.id || '';
    const wiredById = /^(tab-|rail-|hud-|act-|rec-|tech-|sheet-|region-|console-|panel-)/.test(id);
    if (b.onclick || delegated || wiredById || b.closest('[onclick]')) continue;
    if (b.disabled) continue;
    out.dead.push({id: id, cls: (b.className || '').toString().slice(0, 40), text: label(b)});
  }

  // empty cells: a label or a value that is drawn but holds nothing at all
  // a flag or any other image that failed to load: naturalWidth 0 means the browser drew nothing
  for (const img of document.querySelectorAll('img')) {
    if (!visible(img)) continue;
    if (img.getAttribute('src') && (img.naturalWidth === 0 || img.complete === false)) {
      out.empty.push({cls: 'broken-image', text: (img.getAttribute('src') || '').slice(-28)});
    }
  }

  const CELLS = '.stat-value, .pval, .ri-val, .rb b, .hud-stat b, .tile-val, .tech-row-meta, .tp-eff, .gauge-lab';
  for (const c of document.querySelectorAll(CELLS)) {
    if (!visible(c)) continue;
    const t = (c.textContent || '').trim();
    if (t === '' ) out.empty.push({cls: (c.className || '').toString().slice(0, 40), text: ''});
  }

  // Latin text anywhere the player can read it, placeholders included
  const walk = (n) => {
    if (n.nodeType === 3) {
      const t = (n.textContent || '').replace(/[\u200e\u200f\u061c\u202a-\u202e]/g, '').trim();
      if (t && /[A-Za-z]/.test(t) && t.toUpperCase() !== 'IMPERIUM') out.latin.push(t.slice(0, 60));
      return;
    }
    if (n.nodeType !== 1) return;
    if (!visible(n)) return;
    if (n.tagName === 'INPUT' || n.tagName === 'TEXTAREA') {
      for (const a of ['placeholder', 'value', 'aria-label', 'title']) {
        const v = n.getAttribute(a);
        if (v && /[A-Za-z]/.test(v)) out.latin.push(v.slice(0, 60));
      }
      return;
    }
    if (n.tagName === 'IMG') {
      const v = n.getAttribute('alt');
      if (v && /[A-Za-z]/.test(v) && v.trim().toUpperCase() !== 'IMPERIUM') out.latin.push(v.slice(0, 60));
      return;
    }
    for (const c of n.childNodes) walk(c);
  };
  walk(document.body);
  return out;
}"""


def scan(pg, where, report):
    try:
        data = pg.evaluate(SCAN)
    except Exception as error:
        print('scan failed:', where, type(error).__name__, file=sys.stderr)
        return
    for key in ('dead', 'empty', 'latin'):
        for item in data.get(key, []):
            # the language switch says "English" in every language because that is the language it switches to, and
            # it is wired with a listener rather than onclick, so both checks would flag it on every screen
            if isinstance(item, dict) and item.get('id') == 'lang-button':
                continue
            if isinstance(item, str) and item.strip() == 'English':
                continue
            report.append((where, key, item))


def open_menu(pg):
    pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", '#tab-menu')
    pg.wait_for_timeout(300)


def close_sheet(pg):
    # the sheet's own close button, not a hidden class: hiding it behind the app's back leaves its state open
    try:
        if pg.is_visible('#sheet-close'):
            pg.click('#sheet-close', timeout=800)
            pg.wait_for_timeout(150)
    except Exception:
        pass
    pg.evaluate("document.querySelectorAll('.panel-host').forEach(e=>e.classList.add('hidden'))")


def clean_all(pg):
    # a docked panel or a sheet left open from the previous step covers the rail itself, so each step starts clean
    pg.evaluate("()=>{document.querySelectorAll('.panel-host').forEach(e=>{e.classList.add('hidden');e.classList.remove('in','closing');});"
                "var s=document.getElementById('sheet'); if(s) s.classList.add('hidden');"
                "var r=document.getElementById('region'); if(r){r.classList.add('hidden');r.classList.remove('country-card','in');}"
                "var v=document.getElementById('country-veil'); if(v) v.classList.add('hidden');"
                "var b=document.getElementById('actionbar'); if(b&&b.dataset&&b.dataset.wasOpen==='1'){b.classList.remove('hidden');delete b.dataset.wasOpen;}"
                "document.body.classList.remove('panel-open','has-region');}")
    pg.wait_for_timeout(150)


def run_world(pg, cheats, report):
    pg.goto('file://' + ROOT + '/web/index.html?fixtures=fixtures-nato&armed=1' + ('&cheats=1' if cheats else ''))
    pg.wait_for_function('window.__ready === true', timeout=60000)
    pg.evaluate(SETTINGS % ('true' if cheats else 'false'))
    pg.reload()
    pg.wait_for_function('window.__ready === true', timeout=60000)
    tag = 'cheats-on' if cheats else 'cheats-off'
    # the start screen is a screen of its own: its tagline was an English run nobody scanned
    scan(pg, tag + ':start', report)
    pg.evaluate("GSApp.chooseNation('EGY')")
    pg.wait_for_timeout(1400)
    # a selected army turns the map into a "pick a destination" state with its own sentence
    try:
        pg.mouse.click(400, 180)
        pg.wait_for_timeout(600)
        scan(pg, tag + ':army-selected', report)
    except Exception as error:
        print('army-selected scan failed:', type(error).__name__, file=sys.stderr)

    # the console first, before any other screen: it is the screen that only exists while cheats are on
    open_menu(pg)
    try:
        pg.click('[data-menu="console"]', timeout=4000)
        pg.wait_for_timeout(600)
        print('console fields:', pg.evaluate("()=>document.querySelectorAll('.cheat-input').length"),
              '| title', pg.evaluate("()=>(document.getElementById('sheet-title')||{}).innerText"),
              '| world', tag, file=sys.stderr)
        scan(pg, tag + '/menu console', report)
    except Exception as error:
        print('console row failed:', type(error).__name__, file=sys.stderr)
    close_sheet(pg)

    # the map, with nothing open
    scan(pg, tag + '/map', report)

    # a province of ours, and a foreign one (the country card)
    for pid, name in ((2, 'province-card'), (1, 'country-card')):
        pg.evaluate("(p)=>GSApp.selectProvince(p)", pid)
        pg.wait_for_timeout(500)
        scan(pg, tag + '/' + name, report)
    close_sheet(pg)

    # every rail tab
    for sel in ['#tab-empire', '#tab-army', '#tab-navy', '#tab-air', '#tab-research',
                '#tab-constitution', '#tab-diplomacy', '#tab-intel']:
        pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", sel)
        pg.wait_for_timeout(400)
        scan(pg, tag + '/tab ' + sel, report)
        close_sheet(pg)

    # the rail sections, which open their own sheets: politics, intelligence, and whatever else the rail carries
    rail = pg.evaluate("()=>[...document.querySelectorAll('.rail-item')].map(e=>e.getAttribute('data-rail'))")
    for name in rail:
        if not name:
            continue
        # close the way the app closes first: a sheet hidden behind its back can leave its own backdrop in place,
        # and a late response from the previous screen can put a panel back after the clean, so the press is retried
        close_sheet(pg)
        clean_all(pg)
        path = 'pointer'
        try:
            pg.click('[data-rail="' + name + '"]', timeout=3000)
        except Exception:
            close_sheet(pg)
            clean_all(pg)
            pg.wait_for_timeout(300)
            try:
                pg.click('[data-rail="' + name + '"]', timeout=2000)
            except Exception as again:
                # the rail item is still covered: press it with a real click event so the screen behind it is
                # still scanned, and say out loud that the pointer never landed there
                path = 'dom-click'
                blocked = pg.evaluate("""(n)=>{const e=document.querySelector('[data-rail="'+n+'"]');
                    if(!e) return 'missing'; const r=e.getBoundingClientRect();
                    const t=document.elementFromPoint(r.left+r.width/2, r.top+r.height/2);
                    return t? t.tagName+'#'+t.id+'.'+(t.className||'') : 'none';}""", name)
                print('rail pointer blocked:', name, type(again).__name__, 'top=', blocked, file=sys.stderr)
                pg.evaluate("(n)=>{const e=document.querySelector('[data-rail=\"'+n+'\"]'); if(e) e.click();}", name)
        pg.wait_for_timeout(600)
        if path != 'pointer':
            print('rail opened by DOM click:', name, 'title=',
                  pg.evaluate("()=>(document.getElementById('sheet-title')||{}).innerText||''"), file=sys.stderr)
        scan(pg, tag + '/rail ' + name, report)
        close_sheet(pg)

    # the nation drawer and the top-bar sheets
    for sel in ['#hud-nation', '#hud-build']:
        pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", sel)
        pg.wait_for_timeout(400)
        scan(pg, tag + '/hud ' + sel, report)
        close_sheet(pg)

    # the More menu and every row behind it, the console included
    open_menu(pg)
    scan(pg, tag + '/menu', report)
    close_sheet(pg)
    rows = pg.evaluate("()=>[...document.querySelectorAll('[data-menu]')].map(e=>e.getAttribute('data-menu'))")
    for mid in rows:
        close_sheet(pg)
        open_menu(pg)
        try:
            pg.click('[data-menu="' + mid + '"]', timeout=4000)
        except Exception as error:
            print('row click failed:', mid, type(error).__name__, file=sys.stderr)
            continue
        pg.wait_for_timeout(450)
        scan(pg, tag + '/menu ' + mid, report)
        if mid in ('tax', 'autobuild', 'cheats', 'autoarmy', 'reserveup', 'reservedown'):
            # these flip the world; the menu is rebuilt under them, so reopen it before the next row
            close_sheet(pg)
    close_sheet(pg)


def main():
    report = []
    with sync_playwright() as p:
        browser = p.chromium.launch(args=['--allow-file-access-from-files'])
        for cheats in (False, True):
            context = browser.new_context(viewport={'width': 800, 'height': 360},
                                          device_scale_factor=2, has_touch=True, is_mobile=True)
            page = context.new_page()
            run_world(page, cheats, report)
            context.close()
        browser.close()

    seen = set()
    rows = []
    for where, kind, item in report:
        key = (where, kind, json.dumps(item, ensure_ascii=False, sort_keys=True))
        if key in seen:
            continue
        seen.add(key)
        rows.append({'where': where, 'kind': kind, 'item': item})

    for kind in ('dead', 'empty', 'latin'):
        subset = [r for r in rows if r['kind'] == kind]
        print('== ' + kind.upper() + ': ' + str(len(subset)))
        for r in subset[:40]:
            print('  ' + r['where'] + ' | ' + json.dumps(r['item'], ensure_ascii=False)[:160])
    print('TOTAL ' + str(len(rows)))


if __name__ == '__main__':
    main()
