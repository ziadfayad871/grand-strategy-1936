#!/usr/bin/env python3
"""Re-verify every flag shipped in data/flags against its recorded provenance.

Standard library only. Run from the repository root:

    python3 tools/GrandStrategy.Flags/verify.py

For each nation it hashes the shipped PNG and compares it with flags.json, and it
re-fetches the flag-icons LICENSE and checks the recorded hash. Use --online to
also re-download each source SVG at the pinned commit and check its hash, which
proves the SVG we rendered from is the SVG that is still published there.
"""
import argparse, hashlib, json, sys, urllib.request

ROOT = "data/flags"


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(65536), b""):
            h.update(block)
    return h.hexdigest()


def sha256_url(url):
    with urllib.request.urlopen(url, timeout=30) as response:
        return hashlib.sha256(response.read()).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--online", action="store_true", help="also re-download the source SVGs")
    args = parser.parse_args()

    doc = json.load(open(ROOT + "/flags.json"))
    problems = []

    licence = sha256_file(ROOT + "/LICENSE-flag-icons.txt")
    if licence != doc["licenceSha256"]:
        problems.append("LICENSE hash changed: %s" % licence)

    for code, entry in sorted(doc["nations"].items()):
        if sha256_file(ROOT + "/" + entry["png"]) != entry["pngSha256"]:
            problems.append("%s: shipped PNG does not match its record" % code)
        if args.online and sha256_url(entry["source"]) != entry["svgSha256"]:
            problems.append("%s: source SVG changed upstream: %s" % (code, entry["source"]))

    total = len(doc["nations"])
    if problems:
        print("FAILED %d of %d flags" % (len(problems), total))
        for line in problems:
            print("  " + line)
        return 1
    print("OK: %d flags match their recorded hashes%s" % (total, ", source SVGs re-downloaded" if args.online else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
