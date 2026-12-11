"""Fetches the two demographic sources the game uses, and writes them into data/demography as plain CSV with the
source and the retrieval date recorded next to them. Nothing here is invented: the numbers come from the World
Bank population series and the CIA World Factbook's religion field, and the raw responses are kept so a refresh
can be diffed against what the game shipped with.

    python3 tools/data/fetch_demography.py            # refresh both sources
    python3 tools/data/fetch_demography.py --offline  # rebuild the CSVs from the cached raw responses

The province-level split is done by the map pipeline, not here: this file only answers "how many people in this
country, and what do they believe".
"""
import argparse
import csv
import json
import re
import sys
import urllib.request
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "data/demography/raw"
OUT = ROOT / "data/demography"
POP_URL = "https://api.worldbank.org/v2/country/all/indicator/SP.POP.TOTL?format=json&per_page=400&mrnev=1"
FACTBOOK_TREE = "https://api.github.com/repos/factbook/factbook.json/git/trees/master?recursive=1"
FACTBOOK_RAW = "https://raw.githubusercontent.com/factbook/factbook.json/master/"

RELIGION_WORDS = [
    ("muslim", ["muslim", "islam", "sunni", "shia", "shi'a", "ibadi", "alawi"]),
    ("christian", ["christian", "coptic", "catholic", "orthodox", "protestant", "anglican", "evangelical",
                   "pentecostal", "adventist", "lutheran", "baptist", "methodist", "presbyterian", "mormon"]),
    ("jewish", ["jewish", "judaism"]),
    ("hindu", ["hindu"]),
    ("buddhist", ["buddhist", "buddhism"]),
    ("folk", ["folk", "ethnic", "traditional", "animist", "voodoo", "indigenous belief"]),
    ("none", ["none", "unaffiliated", "no religion", "atheist", "agnostic", "non-believer"]),
]


def fetch(url, target, offline):
    if offline and target.exists():
        return target.read_text(encoding="utf-8")
    request = urllib.request.Request(url, headers={"User-Agent": "imperium-data-pipeline"})
    with urllib.request.urlopen(request, timeout=60) as response:
        text = response.read().decode("utf-8")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8")
    return text


def population_rows(offline):
    text = fetch(POP_URL, RAW / "worldbank-population.json", offline)
    payload = json.loads(text)
    year = None
    rows = []
    for entry in payload[1]:
        iso3 = entry.get("countryiso3code") or ""
        value = entry.get("value")
        if not iso3 or value is None:
            continue
        # the API also returns regional aggregates; they carry a non-standard iso code and no country id digits
        if len(iso3) != 3 or not iso3.isalpha():
            continue
        iso2 = entry.get("country", {}).get("id", "")
        rows.append((iso3, iso2, entry.get("country", {}).get("value", ""), int(value), int(entry["date"])))
        year = max(year or 0, int(entry["date"]))
    return rows, year, POP_URL


def factbook_files(offline):
    text = fetch(FACTBOOK_TREE, RAW / "factbook-tree.json", offline)
    tree = json.loads(text)
    paths = []
    for node in tree.get("tree", []):
        path = node.get("path", "")
        # region/xx.json: the per-country files, not the regional indexes
        if path.endswith(".json") and path.count("/") == 1:
            paths.append(path)
    return sorted(paths), FACTBOOK_TREE


def parse_religions(text):
    """'Muslim (predominantly Sunni) 90%, Christian (...) 10%' -> {'muslim': 90.0, 'christian': 10.0}.

    The factbook writes a name, often with a parenthetical aside, then a percentage, separated by commas. Each
    comma-separated chunk is read on its own so a long aside cannot swallow the next religion's name."""
    shares = {}
    for chunk in re.split(r"[,;]", text):
        match = re.search(r"(\d{1,3}(?:\.\d+)?)\s*%", chunk)
        if not match:
            continue
        label = chunk[:match.start()]
        label = re.sub(r"\([^)]*\)", " ", label)      # drop the aside, keep the name
        label = re.sub(r"\b(about|around|roughly|nearly|approx\.?|over|less than|other|includes?)\b", " ", label)
        label = label.lower()
        value = float(match.group(1))
        if not label.strip():
            shares["other"] = shares.get("other", 0.0) + value
            continue
        for bucket, words in RELIGION_WORDS:
            if any(word in label for word in words):
                shares[bucket] = shares.get(bucket, 0.0) + value
                break
        else:
            shares["other"] = shares.get("other", 0.0) + value
    total = sum(shares.values())
    if total <= 0:
        return {}
    # the factbook rounds, so shares rarely add to exactly 100: normalise and keep one decimal
    return {bucket: round(value * 100.0 / total, 1) for bucket, value in shares.items()}


def religion_rows(offline):
    paths, tree_url = factbook_files(offline)
    rows = []
    missing = []
    for index, path in enumerate(paths):
        cache = RAW / "factbook" / path.replace("/", "-")
        try:
            text = fetch(FACTBOOK_RAW + path, cache, offline)
        except Exception as error:  # a single country failing must not lose the rest of the run
            missing.append((path, str(error)))
            continue
        try:
            data = json.loads(text)
            religions = data.get("People and Society", {}).get("Religions", {}).get("text", "")
        except Exception as error:
            missing.append((path, str(error)))
            continue
        shares = parse_religions(religions)
        code = Path(path).stem.upper()
        if not shares:
            missing.append((path, "no religion percentages in the factbook text"))
            continue
        for bucket, share in sorted(shares.items()):
            rows.append((code, bucket, share, religions))
    return rows, missing, tree_url


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--offline", action="store_true", help="rebuild from the cached raw responses")
    args = parser.parse_args()
    today = date.today().isoformat()

    population, year, pop_url = population_rows(args.offline)
    OUT.mkdir(parents=True, exist_ok=True)
    with (OUT / "country-population.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["iso3", "iso2", "country", "population", "year", "source", "retrieved"])
        for iso3, iso2, country, value, row_year in sorted(population):
            writer.writerow([iso3, iso2, country, value, row_year, pop_url, today])

    religions, missing, tree_url = religion_rows(args.offline)
    with (OUT / "country-religion.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["iso2", "religion", "percent", "source", "retrieved", "as_published"])
        for code, bucket, share, published in religions:
            writer.writerow([code, bucket, share, tree_url, today, published])

    print("population: %d countries, year %d -> data/demography/country-population.csv" % (len(population), year))
    print("religion: %d rows across %d countries -> data/demography/country-religion.csv"
          % (len(religions), len(set(row[0] for row in religions))))
    with (OUT / "missing-religion.txt").open("w", encoding="utf-8") as handle:
        for path, reason in missing:
            handle.write("%s\t%s\n" % (path, reason))
    if missing:
        print("religion missing for %d entries (listed in data/demography/missing-religion.txt):" % len(missing))
        for path, reason in missing[:10]:
            print("  %s: %s" % (path, reason))
    return 0


if __name__ == "__main__":
    sys.exit(main())
