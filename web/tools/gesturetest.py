"""Drives the map's real pointer handlers with synthetic multi-touch and asserts the gestures compose:
a drag keeps panning while a second finger is added and pinching, and the finger left after the pinch
keeps panning instead of dying until it is lifted."""
import json
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
WIDTH, HEIGHT, DPR = 800, 360, 3

SCRIPT = """
async () => {
  const canvas = document.getElementById('map');
  const frame = () => new Promise(r => requestAnimationFrame(() => r()));
  const fire = (type, id, x, y) => canvas.dispatchEvent(new PointerEvent(type, {
    pointerId: id, clientX: x, clientY: y, bubbles: true, cancelable: true, pointerType: 'touch', isPrimary: id === 1
  }));
  const view = () => ({ scale: window.GSApp.view().scale, x: window.GSApp.view().x, y: window.GSApp.view().y });
  const out = {};

  // 1. one finger drags
  fire('pointerdown', 1, 400, 180);
  for (let i = 1; i <= 6; i++) { fire('pointermove', 1, 400 + i * 6, 180); await frame(); }
  const afterDrag = view();

  // 2. second finger lands while the first is still down, then both pinch apart and slide together
  fire('pointerdown', 2, 480, 180);
  for (let i = 1; i <= 10; i++) {
    fire('pointermove', 1, 436 - i * 5, 180 + i * 2);
    fire('pointermove', 2, 480 + i * 5, 180 + i * 2);
    await frame();
  }
  const afterPinch = view();

  // 3. the second finger lifts and the first one keeps dragging, still without lifting
  fire('pointerup', 2, 530, 200);
  await frame();
  const beforeContinue = view();
  for (let i = 1; i <= 8; i++) { fire('pointermove', 1, 386 - i * 5, 200 + i * 3); await frame(); }
  const afterContinue = view();
  fire('pointerup', 1, 346, 224);
  await frame();

  out.afterDrag = afterDrag;
  out.afterPinch = afterPinch;
  out.beforeContinue = beforeContinue;
  out.afterContinue = afterContinue;
  return out;
}
"""

def main():
    with sync_playwright() as p:
        browser = p.chromium.launch(args=["--allow-file-access-from-files"])
        page = browser.new_page(viewport={"width": WIDTH, "height": HEIGHT}, device_scale_factor=DPR)
        errors = []
        page.on("pageerror", lambda e: errors.append(str(e)))
        page.goto("file://%s/web/index.html?fixtures=fixtures-2026" % ROOT)
        page.wait_for_function("window.__ready === true", timeout=60000)
        page.evaluate("tag => GSApp.chooseNation(tag)", "EGY")
        page.wait_for_function("window.GSApp.state() !== null", timeout=60000)
        page.evaluate("window.GSApp.fit()")
        page.wait_for_timeout(250)
        out = page.evaluate(SCRIPT)
        page.screenshot(path="/downloads/gs/gesture-after-pan.png")

        panned = abs(out["afterDrag"]["x"]) > 1
        zoomed = out["afterPinch"]["scale"] > out["afterDrag"]["scale"] * 1.05
        panned_during_pinch = abs(out["afterPinch"]["x"] - out["afterDrag"]["x"]) > 3 or \
                              abs(out["afterPinch"]["y"] - out["afterDrag"]["y"]) > 3
        kept_panning = abs(out["afterContinue"]["x"] - out["beforeContinue"]["x"]) > 3 or \
                       abs(out["afterContinue"]["y"] - out["beforeContinue"]["y"]) > 3

        print(json.dumps({k: round(v, 3) if isinstance(v, float) else {kk: round(vv, 3) for kk, vv in v.items()}
                          for k, v in out.items()}, indent=2))
        print("drag pans:", panned)
        print("pinch zooms:", zoomed)
        print("map moves while pinching:", panned_during_pinch)
        print("finger left after pinch keeps panning:", kept_panning)
        print("page errors:", errors)
        assert not errors, errors
        assert panned and zoomed and panned_during_pinch and kept_panning, "gesture composition broken"
        print("OK: gestures compose")
        browser.close()

if __name__ == "__main__":
    main()
