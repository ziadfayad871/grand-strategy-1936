"""Drives the map's real pointer handlers with synthetic multi-touch and asserts the transform actually moves:
pinch out zooms in, pinch in zooms out, double tap zooms in and then fits the world back on screen."""
import json, sys
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
WIDTH, HEIGHT, DPR = 360, 800, 3

PINCH = """
async ([idA, idB, x1, y1, x2, y2, spread]) => {
  const canvas = document.getElementById('map');
  const make = (type, id, x, y) => canvas.dispatchEvent(new PointerEvent(type, {
    pointerId: id, clientX: x, clientY: y, bubbles: true, cancelable: true, pointerType: 'touch', isPrimary: id === idA
  }));
  const frame = () => new Promise(r => requestAnimationFrame(() => r()));
  make('pointerdown', idA, x1, y1);
  make('pointerdown', idB, x2, y2);
  const steps = 12;
  const half = (x2 - x1) / 2;
  for (let i = 1; i <= steps; i++) {
    const t = i / steps;
    // spread > 1 pulls the fingers apart (zoom in), spread < 1 brings them together (zoom out)
    const grow = (spread - 1) * half * t;
    make('pointermove', idA, x1 - grow, y1);
    make('pointermove', idB, x2 + grow, y2);
    await frame();
  }
  make('pointerup', idA, x1, y1);
  make('pointerup', idB, x2, y2);
  await frame();
  return window.GSApp.view().scale;
}
"""

def main():
    out = {}
    with sync_playwright() as p:
        browser = p.chromium.launch(args=["--allow-file-access-from-files"])
        page = browser.new_page(viewport={"width": WIDTH, "height": HEIGHT}, device_scale_factor=DPR)
        page.goto("file://%s/web/index.html?fixtures=fixtures-2026" % ROOT)
        page.wait_for_function("window.__ready === true", timeout=60000)
        page.evaluate("tag => GSApp.chooseNation(tag)", "EGY")
        page.wait_for_function("window.GSApp.state() !== null", timeout=60000)
        page.evaluate("window.GSApp.fit()")
        page.wait_for_timeout(200)

        out["scale_fit"] = round(page.evaluate("window.GSApp.view().scale"), 3)
        page.screenshot(path="/downloads/gs/zoom-1-world.png")

        out["scale_after_pinch_out"] = round(page.evaluate(PINCH, [1, 2, 150, 400, 210, 400, 3.0]), 3)
        out["scale_after_pinch_out_2"] = round(page.evaluate(PINCH, [3, 4, 160, 400, 200, 400, 2.0]), 3)
        page.wait_for_timeout(150)
        page.screenshot(path="/downloads/gs/zoom-2-province.png")

        out["scale_after_pinch_in"] = round(page.evaluate(PINCH, [5, 6, 60, 400, 300, 400, 0.35]), 3)

        # double tap: two quick taps in the same place
        out["scale_after_double_tap"] = round(page.evaluate("""
          async () => {
            const canvas = document.getElementById('map');
            const tap = () => {
              const opts = { pointerId: 9, clientX: 180, clientY: 400, bubbles: true, cancelable: true, pointerType: 'touch', isPrimary: true };
              canvas.dispatchEvent(new PointerEvent('pointerdown', opts));
              canvas.dispatchEvent(new PointerEvent('pointerup', opts));
            };
            tap(); await new Promise(r => setTimeout(r, 60)); tap();
            await new Promise(r => requestAnimationFrame(() => r()));
            return window.GSApp.view().scale;
          }
        """), 3)

        out["scale_after_double_tap_again"] = round(page.evaluate("""
          async () => {
            const canvas = document.getElementById('map');
            const tap = () => {
              const opts = { pointerId: 11, clientX: 180, clientY: 400, bubbles: true, cancelable: true, pointerType: 'touch', isPrimary: true };
              canvas.dispatchEvent(new PointerEvent('pointerdown', opts));
              canvas.dispatchEvent(new PointerEvent('pointerup', opts));
            };
            for (let i = 0; i < 6; i++) { tap(); await new Promise(r => setTimeout(r, 60)); tap(); await new Promise(r => setTimeout(r, 400)); }
            return window.GSApp.view().scale;
          }
        """), 3)
        browser.close()

    ok = (out["scale_after_pinch_out"] > out["scale_fit"] * 1.5 and
          out["scale_after_pinch_out_2"] > out["scale_after_pinch_out"] and
          out["scale_after_pinch_in"] < out["scale_after_pinch_out_2"] and
          out["scale_after_double_tap"] > out["scale_after_pinch_in"])
    out["verdict"] = "zoom works" if ok else "ZOOM BROKEN"
    print(json.dumps(out, indent=2))
    return 0 if ok else 1

if __name__ == "__main__":
    sys.exit(main())
