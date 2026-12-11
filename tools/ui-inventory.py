"""Every Latin string the Arabic interface still shows.

Covers what the screens actually render, not just what the DOM happens to hold:
  * the province card, every panel tab, the More menu and every screen behind it;
  * the console, in a world with cheats on and in one with them off;
  * text painted into the map canvas (province labels);
  * placeholder and value attributes, which are never text nodes.

Run from the repo root:  python3 tools/ui-inventory.py
"""
import json
import os
import re
import sys

from playwright.sync_api import sync_playwright

LATIN = re.compile(r'[A-Za-z]')
ROOT = os.getcwd()

# the settings a phone would have: Arabic, 2026
SETTINGS = ("localStorage.setItem('gs.settings', JSON.stringify("
            "{difficulty:1,era:'2026',cheats:%s,lang:'ar',speed:2,size:'m'}))")

SCAN = """() => {
  const res = [];
  const push = (t) => { const v = (t || '').trim(); if (v) res.push(v); };
  const walk = (n) => {
    if (n.nodeType === 3) { push(n.textContent); return; }
    if (n.nodeType !== 1) return;
    const cs = getComputedStyle(n);
    if (cs.display === 'none' || cs.visibility === 'hidden') return;
    if (n.tagName === 'INPUT' || n.tagName === 'TEXTAREA') {
      push(n.getAttribute('placeholder'));
      push(n.value);
      push(n.getAttribute('aria-label'));
      push(n.getAttribute('title'));
      return;
    }
    if (n.tagName === 'IMG') push(n.getAttribute('alt'));
    for (const c of n.childNodes) walk(c);
  };
  walk(document.body);
  return res;
}"""


BRAND = {'IMPERIUM'}


SEEN = {'n': 0}


def scan(pg, where, found):
    texts = pg.evaluate(SCAN)
    SEEN['n'] += len(texts)
    for text in texts:
        if not LATIN.search(text):
            continue
        if text.strip().upper() in BRAND:
            continue          # the game's own name stays in Latin, on purpose
        found.append((where, text[:100]))



def tap(pg, selector, wait=500):
    """A real click, the path a finger takes. Synthetic calls into onclick proved not to be evidence: they
    reported the console as empty while a real tap on the same row showed its four fields."""
    try:
        pg.click(selector, timeout=4000)
    except Exception as error:
        print('tap failed:', selector, type(error).__name__, file=sys.stderr)
        return False
    pg.wait_for_timeout(wait)
    return True


def run_world(pg, cheats, found):
    pg.goto('file://' + ROOT + '/web/index.html?fixtures=fixtures-nato&armed=1' +
            ('&cheats=1' if cheats else ''))
    pg.wait_for_function('window.__ready === true', timeout=60000)
    pg.evaluate(SETTINGS % ('true' if cheats else 'false'))
    pg.reload()
    pg.wait_for_function('window.__ready === true', timeout=60000)
    pg.evaluate("GSApp.chooseNation('EGY')")
    pg.wait_for_timeout(2200)
    tag = 'cheats-on' if cheats else 'cheats-off'

    # the console first, and through a real tap on its row: this is the screen that fooled us twice
    pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", '#tab-menu')
    pg.wait_for_timeout(700)
    if tap(pg, '[data-menu="console"]', 900):
        title = pg.evaluate("() => document.getElementById('sheet-title').innerText")
        fields = pg.evaluate("() => document.querySelectorAll('.cheat-input').length")
        print('console sheet:', title, '| fields:', fields, file=sys.stderr)
        scan(pg, tag + '/console', found)
    pg.evaluate("document.getElementById('sheet').classList.add('hidden')")

    # province card
    pg.evaluate("GSApp.selectProvince(1)")
    pg.wait_for_timeout(800)
    scan(pg, tag + '/province-card', found)
    pg.evaluate("document.getElementById('region').classList.add('hidden')")

    # every panel tab
    for sel in ['#tab-empire', '#tab-army', '#tab-navy', '#tab-air', '#tab-research',
                '#tab-constitution', '#tab-diplomacy', '#tab-intel']:
        pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", sel)
        pg.wait_for_timeout(600)
        scan(pg, tag + '/panel ' + sel, found)
        pg.evaluate("document.querySelectorAll('.panel-host').forEach(e=>e.classList.add('hidden'))")

    # the More menu and every screen behind it
    # the console first: the entries below it toggle the world's switches, and the console's own rows
    # are only there while cheats are on
    menu_ids = ['console', 'diplomacy', 'orgs', 'debts', 'catchup', 'why', 'book', 'score',
                'tax', 'autobuild', 'cheats', 'autoarmy', 'reserveup', 'reservedown']
    pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", '#tab-menu')
    pg.wait_for_timeout(700)
    scan(pg, tag + '/menu', found)
    for mid in menu_ids:
        pg.evaluate("document.getElementById('sheet').classList.add('hidden')")
        pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", '#tab-menu')
        pg.wait_for_timeout(350)
        opened = pg.evaluate("""(m) => { const e=document.querySelector('[data-menu="'+m+'"]');
            if (!e) return false; e.onclick({target:e}); return true; }""", mid)
        if not opened:
            continue
        pg.wait_for_timeout(800)
        scan(pg, tag + '/menu/' + mid, found)

    # the console in a world where cheats are off, unlocked from the sheet
    if not cheats:
        pg.evaluate("document.getElementById('sheet').classList.add('hidden')")
        pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", '#tab-menu')
        pg.wait_for_timeout(350)
        pg.evaluate("()=>{const e=document.querySelector('[data-menu=\"console\"]'); e.onclick({target:e});}")
        pg.wait_for_timeout(700)
        scan(pg, tag + '/console-locked', found)


    latin = [w for w in found if w[0].startswith(tag + '/')]
    print('WORLD', tag, '| Latin strings:', len(latin), '| strings read so far:', SEEN['n'], file=sys.stderr)


def main():
    found = []
    with sync_playwright() as p:
        browser = p.chromium.launch(args=['--allow-file-access-from-files'])
        for cheats in (False, True):
            context = browser.new_context(viewport={'width': 800, 'height': 360},
                                          device_scale_factor=3, has_touch=True, is_mobile=True)
            page = context.new_page()
            page.add_init_script("""window.__labels=[];
              (function(){ const orig = CanvasRenderingContext2D.prototype.fillText;
              CanvasRenderingContext2D.prototype.fillText = function(t,x,y){
                window.__labels.push(String(t)); return orig.apply(this, arguments); }; })();""")
            run_world(page, cheats, found)
            tag = 'cheats-on' if cheats else 'cheats-off'
            for label in page.evaluate("() => (window.__labels || [])"):
                if LATIN.search(label):
                    found.append((tag + '/map-label', label[:100]))
            context.close()
        browser.close()

    seen = set()
    rows = []
    for where, text in found:
        key = (where, text)
        if key in seen:
            continue
        seen.add(key)
        rows.append([where, text])
    print(json.dumps(rows, ensure_ascii=False, indent=0))
    print('TOTAL', len(rows))
    return 0


if __name__ == '__main__':
    sys.exit(main())
