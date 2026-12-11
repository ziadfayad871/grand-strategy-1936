'''Every Latin string the Arabic interface still shows, across the map labels, the province card,
every panel tab, and the More menu with every screen behind it. Run from the repo root: python3 tools/ui-inventory.py'''
import os
from playwright.sync_api import sync_playwright
import re, json
LAT = re.compile(r'[A-Za-z]')

def scan(pg, where, out):
    items = pg.evaluate("""() => {
      const res=[];
      const walk=(n)=>{ if(n.nodeType===3){ const t=(n.textContent||'').trim(); if(t) res.push(t); }
        else if(n.nodeType===1){ const cs=getComputedStyle(n); if(cs.display==='none'||cs.visibility==='hidden') return;
          for(const c of n.childNodes) walk(c); } };
      walk(document.body);
      // anything drawn into a canvas is text the DOM never holds
      return res; }""")
    for t in items:
        if LAT.search(t): out.append((where, t[:90]))

with sync_playwright() as p:
    b=p.chromium.launch(args=['--allow-file-access-from-files'])
    c=b.new_context(viewport={'width':800,'height':360},device_scale_factor=3,has_touch=True,is_mobile=True)
    pg=c.new_page()
    pg.add_init_script("""window.__labels=[];
      (function(){ const orig = CanvasRenderingContext2D.prototype.fillText;
      CanvasRenderingContext2D.prototype.fillText = function(t,x,y){ window.__labels.push(String(t)); return orig.apply(this, arguments); }; })();""")
    pg.goto('file://' + os.getcwd() + '/web/index.html?fixtures=fixtures-nato&armed=1')
    pg.wait_for_function('window.__ready === true', timeout=60000)
    pg.evaluate("localStorage.setItem('gs.settings', JSON.stringify({difficulty:1,era:'2026',cheats:false,lang:'ar',speed:2,size:'m'}))")
    pg.reload(); pg.wait_for_function('window.__ready === true', timeout=60000)
    pg.evaluate("GSApp.chooseNation('EGY')"); pg.wait_for_timeout(2500)
    out=[]
    # map labels drawn on the canvas
    labels = pg.evaluate("() => window.__labels.slice()")
    for t in labels:
        if LAT.search(t): out.append(('map-label', t[:90]))
    # the province card
    pg.evaluate("GSApp.selectProvince(1)"); pg.wait_for_timeout(900)
    scan(pg,'province-card',out)
    # every panel tab
    for sel in ['#tab-empire','#tab-army','#tab-research','#tab-diplomacy','#tab-constitution','#tab-intel']:
        pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", sel)
        pg.wait_for_timeout(700); scan(pg, 'panel '+sel, out)
        pg.evaluate("document.querySelectorAll('.panel-host').forEach(e=>e.classList.add('hidden'))")
    # the More menu and everything behind it
    pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", '#tab-menu')
    pg.wait_for_timeout(800); scan(pg,'menu',out)
    for mid in ['diplomacy','orgs','debts','catchup','why','book','score','tax','console']:
        pg.evaluate("document.getElementById('sheet').classList.add('hidden')")
        pg.evaluate("(s)=>{const e=document.querySelector(s); if(e&&e.onclick) e.onclick({target:e});}", '#tab-menu')
        pg.wait_for_timeout(400)
        pg.evaluate("(m)=>{const e=document.querySelector('[data-menu=\"'+m+'\"]'); if(e&&e.onclick) e.onclick({target:e});}", mid)
        pg.wait_for_timeout(900); scan(pg,'menu/'+mid,out)
    seen=set(); rows=[]
    for w,t in out:
        k=(w,t)
        if k in seen: continue
        seen.add(k); rows.append([w,t])
    print(json.dumps(rows, ensure_ascii=False, indent=0))
    print('TOTAL', len(rows))
    b.close()
