#!/usr/bin/env python3
"""Render the game page in a headless browser at phone size and save what it actually looks like.

This is the only honest way to check a UI we cannot install on a phone from here: the page is the same
one the WebView loads, the payloads come from the fixture dump (real simulation output), and the images
this writes are the images a person would see.

    python3 web/tools/shoot.py [--fixtures fixtures-2026] [--out docs/design/screenshots]
"""
import argparse
import http.server
import json
import os
import pathlib
import socketserver
import threading

from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parents[2]
WIDTH, HEIGHT, DPR = 360, 800, 3


class QuietHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)

    def log_message(self, *args):
        pass


def serve():
    httpd = socketserver.TCPServer(("127.0.0.1", 0), QuietHandler)
    port = httpd.server_address[1]
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    return httpd, port


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fixtures", default="fixtures-2026")
    parser.add_argument("--out", default="docs/design/screenshots")
    parser.add_argument("--nation", default="EGY")
    args = parser.parse_args()

    out = ROOT / args.out
    out.mkdir(parents=True, exist_ok=True)

    own = json.loads((ROOT / "web" / args.fixtures / "province-own.json").read_text(encoding="utf-8"))
    other = json.loads((ROOT / "web" / args.fixtures / "province-other.json").read_text(encoding="utf-8"))
    own_id = own["panel"]["province"]
    other_id = other["panel"]["province"]

    httpd, port = serve()
    shots = []
    try:
        with sync_playwright() as playwright:
            browser = playwright.chromium.launch()
            page = browser.new_page(viewport={"width": WIDTH, "height": HEIGHT}, device_scale_factor=DPR)
            errors = []
            page.on("pageerror", lambda error: errors.append(str(error)))
            page.goto("http://127.0.0.1:%d/web/index.html?fixtures=%s" % (port, args.fixtures))
            page.wait_for_function("window.__ready === true", timeout=60000)

            page.wait_for_timeout(400)
            path = out / "01-start.png"
            page.screenshot(path=str(path))
            shots.append(path)

            page.evaluate("tag => GSApp.chooseNation(tag)", args.nation)
            page.wait_for_function("window.GSApp.state() !== null", timeout=30000)
            page.wait_for_timeout(700)
            path = out / "02-map.png"
            page.screenshot(path=str(path))
            shots.append(path)

            page.evaluate("id => GSApp.selectProvince(id)", own_id)
            page.wait_for_timeout(600)
            path = out / "03-province-panel.png"
            page.screenshot(path=str(path))
            shots.append(path)

            page.evaluate("() => GSApp.openPanel('why')")
            page.wait_for_timeout(600)
            path = out / "04-why-panel.png"
            page.screenshot(path=str(path))
            shots.append(path)

            page.evaluate("() => document.getElementById('sheet-close').click()")
            page.evaluate("() => GSApp.openPanel('catchup')")
            page.wait_for_timeout(600)
            path = out / "05-catchup.png"
            page.screenshot(path=str(path))
            shots.append(path)

            page.evaluate("() => document.getElementById('sheet-close').click()")
            page.evaluate("() => GSApp.openPanel('book')")
            page.wait_for_timeout(600)
            path = out / "06-book.png"
            page.screenshot(path=str(path))
            shots.append(path)

            page.evaluate("() => document.getElementById('sheet-close').click()")
            page.evaluate("id => GSApp.selectProvince(id)", other_id)
            page.wait_for_timeout(600)
            path = out / "07-other-province.png"
            page.screenshot(path=str(path))
            shots.append(path)

            if errors:
                print("PAGE ERRORS:")
                for error in errors:
                    print("  " + error)
            browser.close()
    finally:
        httpd.shutdown()

    for path in shots:
        print("%s  %d bytes" % (path, path.stat().st_size))


if __name__ == "__main__":
    main()
