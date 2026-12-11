"""Measures the page the phone runs: first paint of the map, frames while panning, frames while zooming, and the
time from a tap to the province panel. Loaded from a file:// URL with the APK's asset set, like the phone."""
import json, statistics, sys
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
WIDTH, HEIGHT, DPR = 360, 800, 3

FRAME_PROBE = """
window.__frames = [];
(function loop(){
  let last = performance.now();
  function step(now){ window.__frames.push(now - last); last = now; requestAnimationFrame(step); }
  requestAnimationFrame(step);
})();
"""

def stats(samples):
    samples = [s for s in samples if s >= 0]
    if not samples: return {}
    samples.sort()
    return {
        "count": len(samples),
        "median_ms": round(statistics.median(samples), 1),
        "p95_ms": round(samples[int(len(samples) * 0.95) - 1], 1),
        "worst_ms": round(samples[-1], 1),
        "over_16ms": sum(1 for s in samples if s > 16.7),
    }

def main():
    fixtures = sys.argv[1] if len(sys.argv) > 1 else "fixtures-2026"
    out = {}
    with sync_playwright() as p:
        browser = p.chromium.launch(args=["--allow-file-access-from-files"])
        page = browser.new_page(viewport={"width": WIDTH, "height": HEIGHT}, device_scale_factor=DPR)
        page.goto("file://%s/web/index.html?fixtures=%s" % (ROOT, fixtures))
        page.wait_for_function("window.__ready === true", timeout=60000)

        start = page.evaluate("performance.now()")
        page.evaluate("tag => GSApp.chooseNation(tag)", "EGY")
        page.wait_for_function("window.GSApp.state() !== null", timeout=60000)
        out["map_first_paint_ms"] = round(page.evaluate("performance.now()") - start, 1)

        page.evaluate(FRAME_PROBE)
        page.wait_for_timeout(300)

        # pan: 60 pointer moves across the map
        page.evaluate("window.__frames = []")
        page.mouse.move(WIDTH / 2, HEIGHT / 2)
        page.mouse.down()
        for i in range(60):
            page.mouse.move(WIDTH / 2 + (i - 30) * 2, HEIGHT / 2 + (i % 10) * 3)
        page.mouse.up()
        page.wait_for_timeout(200)
        out["pan"] = stats(page.evaluate("window.__frames"))

        # zoom: wheel across the full range, in and out
        page.evaluate("window.__frames = []")
        for i in range(40):
            page.mouse.wheel(0, -120)
        for i in range(40):
            page.mouse.wheel(0, 120)
        page.wait_for_timeout(200)
        out["zoom"] = stats(page.evaluate("window.__frames"))

        # worst case: fastest speed with the AI running, zoomed out to the whole world, then dragged and zoomed
        page.click("#clock-button")
        for _ in range(4):
            page.click("#speed-button")
            page.wait_for_timeout(60)
        for _ in range(60):
            page.mouse.wheel(0, 120)
        page.wait_for_timeout(500)

        page.evaluate("window.__frames = []")
        worst_start = page.evaluate("performance.now()")
        page.mouse.move(WIDTH / 2, HEIGHT / 2)
        page.mouse.down()
        for i in range(60):
            page.mouse.move(WIDTH / 2 + ((i % 20) - 10) * 6, HEIGHT / 2 + ((i % 12) - 6) * 6)
            if i % 10 == 0: page.wait_for_timeout(120)   # let ticks land mid-gesture
        page.mouse.up()
        for _ in range(30):
            page.mouse.wheel(0, -120)
        page.wait_for_timeout(200)
        out["worst_case_frames"] = stats(page.evaluate("window.__frames"))
        out["worst_case_ms"] = round(page.evaluate("performance.now()") - worst_start, 1)
        page.click("#clock-button")

        # tap -> province panel on screen
        page.evaluate("window.__frames = []")
        tap_start = page.evaluate("performance.now()")
        page.mouse.click(WIDTH / 2, HEIGHT * 0.6)
        page.wait_for_function("document.getElementById('panel-title') && document.getElementById('panel-title').textContent.length > 0", timeout=30000)
        out["tap_to_panel_ms"] = round(page.evaluate("performance.now()") - tap_start, 1)
        out["tap_frames"] = stats(page.evaluate("window.__frames"))
        out["long_tasks"] = page.evaluate("window.__longTasks || 0")
        browser.close()
    print(json.dumps(out, indent=2))

if __name__ == "__main__":
    main()
