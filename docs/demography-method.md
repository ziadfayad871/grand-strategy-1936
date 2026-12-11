# How province population is produced

The map carries a population per province. Nothing in it is invented: every number traces to a
published source, and the pipeline is re-runnable from raw downloads kept in the repo.

## Sources

| What | Source | Where |
| --- | --- | --- |
| Country population | World Bank `SP.POP.TOTL`, latest value per country | `data/demography/country-population.csv` |
| Religion shares | CIA World Factbook "Religions" field (public factbook.json mirror) | `data/demography/country-religion.csv` |
| First-level division population, where published | National statistics via Wikipedia tables (CAPMAS for Egypt, Nov 2023) | `data/demography/admin1-population.csv` |
| City locations and their published populations | Natural Earth `ne_10m_populated_places` | fetched by `tools/data/` scripts, cached outside the repo |
| Province outlines | Natural Earth `ne_10m_admin_1_states_provinces` | same |

`tools/data/fetch_demography.py` downloads the first two and records the source URL, retrieval date
and the source's own wording in every row. `data/demography/README.md` describes the buckets.

## The split, in order of authority

1. **Published first-level figures win.** If `admin1-population.csv` has a row for a country and
   division, that division gets that population. Names are matched case- and punctuation-insensitively,
   with a leading "Al "/"El " dropped and a small alias table for spellings that differ between
   Natural Earth and the national source (`Qalyubia`/`Qalyubiyya`, `Menoufia`/`Monufia`,
   `Fayoum`/`Faiyum`, `Kena`/`Qena`, `Assiut`/`Asyut`, `Suhag`/`Sohag`, `Dumyat`/`Damietta`).
2. **What is left of the country total is estimated**, by weighting each remaining province with
   the population of the cities inside it (Natural Earth `POP_MAX`, assigned to a province by
   point-in-polygon) plus an area term for the countryside:
   `weight = sum(cityPopulation ^ exponent) + areaSquareDegrees * ruralWeight`.
   Defaults: `--city-exponent 1.0`, `--rural-weight 50.0`.
3. **The country is scaled to the World Bank total.** If the published figures cover the whole
   country, they are scaled by `worldBankTotal / sum(published)` so shares stay exactly as published
   and the national total still matches the World Bank. If they cover only part of it, the published
   divisions keep their own figures and the remainder is split across the rest by weight.

## Why not one exponent everywhere

A single city exponent cannot serve both a country of city-states and a country of desert
governorates. Egypt at exponent 1.0 with no admin-1 data gave Cairo 49.5M and Alexandria 17.3M,
because Cairo, Giza and Qalyubia all contain parts of the same built-up area and Natural Earth's
`POP_MAX` counts the whole metro in each. Lowering the exponent to 0.8 cut Cairo to 36.1M and
Alexandria to 15.6M but inflated North Sinai to 1.26M. There is no single number that is right for
both ends, which is why published admin-1 figures come first and the estimate is a fallback.

## Egypt, before and after

| Province | Area estimate (v1.4.0) | After admin-1 anchors | Published (CAPMAS Nov 2023) |
| --- | --- | --- | --- |
| Cairo | 49,500 | 11,603 | 10,456,284 |
| Alexandria | 17,300 | 6,329 | 5,703,824 |
| Giza | 11,200 | 10,580 | 9,534,283 |
| North Sinai | 3,400 | 604 | 544,494 |
| Red Sea | 795 | 454 | 409,394 |
| New Valley | 244 | 360 | 324,600 |

Figures in thousands. The anchored column is the published figure scaled by 1.110 (World Bank 2025
total 118,365,995 / CAPMAS 2023 sum 106,668,704), so the provinces still add up to the country.

## What is still estimated

Only countries with a row in `admin1-population.csv` are anchored; today that is Egypt. Everywhere
else the city-plus-area estimate stands, which is right in shape but can be badly off where a metro
straddles several provinces. Adding a country is a matter of adding its rows to that CSV with the
source recorded, then re-running the pipeline: no code change.

## Running it

```
dotnet run --project tools/GrandStrategy.MapPipeline -c Release -- \
  --admin1 ~/data-dl/admin1.geojson --places ~/data-dl/places.geojson \
  --mapping data/mappings/nations-2026.json --demography data/demography \
  --out data/provinces/world-2026.gsmap --manifest data/provinces/world-2026.manifest.json
```

`GS_DEMOGRAPHY_DEBUG=1` prints every province of every country with its weight, city contribution,
area contribution and final population, so a number can be checked against the source before shipping.
