"""Start-screen smoke test: open the real page, switch to each era, and start a game in both worlds.

A screen that throws on a missing element has shipped before; this runs the actual page in Chromium and fails
on any page error, on the error banner, or on a start that never reaches the map. Run it before a release.

    python3 tools/audit/start-smoke.py
"""
import pathlib
import sys
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parents[2]
FAILURES = []


def run_era(page, era, nation_tag):
    page.goto('file://%s/web/index.html' % ROOT)
    page.wait_for_function('window.__ready === true', timeout=60000)
    # switch to the era through the tile the player presses
    page.evaluate("era => { var b = Array.from(document.querySelectorAll('#era-row .btn')).find(x => x.dataset.era === era); if (!b) throw new Error('no era tile ' + era); b.click(); }", era)
    page.wait_for_timeout(900)
    banner = page.evaluate("() => { var b = document.getElementById('error-banner'); return b && !b.classList.contains('hidden') ? b.textContent : ''; }")
    if banner:
        FAILURES.append('%s: error banner after switching era: %s' % (era, banner))
        return
    count = page.evaluate("() => document.querySelectorAll('#nation-list .nation-row').length")
    if count < 50:
        FAILURES.append('%s: nation list has %d rows' % (era, count))
        return
    page.evaluate("tag => GSApp.chooseNation(tag)", nation_tag)
    page.wait_for_function('window.GSApp.state() !== null', timeout=45000)
    page.wait_for_timeout(700)
    hidden = page.evaluate("() => document.getElementById('game').classList.contains('hidden')")
    if hidden:
        FAILURES.append('%s: the game screen never appeared' % era)
    # the harness answers every era with the same stored world, so the check here is that the page itself is on
    # the era that was chosen and that the game screen came up; the native bridge is what serves the real map
    chosen = page.evaluate("() => window.GSApp.era()")
    if str(chosen) != era:
        FAILURES.append('%s: the page is still on era %s' % (era, chosen))


def main():
    with sync_playwright() as p:
        browser = p.chromium.launch(args=['--allow-file-access-from-files'])
        page = browser.new_page(viewport={'width': 800, 'height': 360}, device_scale_factor=2)
        errors = []
        page.on('pageerror', lambda e: errors.append(str(e)))
        run_era(page, '2026', 'EGY')
        run_era(page, '1936', 'DEU')
        browser.close()
    for error in errors:
        FAILURES.append('page error: ' + error)
    if FAILURES:
        print('FAIL')
        for failure in FAILURES:
            print('  ' + failure)
        return 1
    print('OK: both eras load and start from the start screen, no page errors')
    return 0


if __name__ == '__main__':
    sys.exit(main())
