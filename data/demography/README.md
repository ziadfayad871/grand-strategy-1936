# Demography data

Two sources, both fetched by `python3 tools/data/fetch_demography.py` and both kept with their raw responses so a
refresh can be diffed instead of trusted.

## Population

- Source: World Bank, indicator `SP.POP.TOTL` (Population, total), most recent value per country.
- URL: `https://api.worldbank.org/v2/country/all/indicator/SP.POP.TOTL?format=json&per_page=400&mrnev=1`
- Written to: `country-population.csv` (iso3, country, population, year, source, retrieved)
- The year column is the year the World Bank published for that country, so a refresh that moves a country to a
  newer estimate shows up as a changed year rather than a silent number change.

## Religion

- Source: CIA World Factbook, the "Religions" field under People and Society, per country.
- Mirror: `github.com/factbook/factbook.json` (the public JSON mirror of the Factbook), file per country.
- Written to: `country-religion.csv` (iso2, religion, percent, source, retrieved, as_published). The
  `as_published` column keeps the factbook's own wording so any parsing decision can be checked against it.
- Buckets: muslim, christian, jewish, hindu, buddhist, folk, none, other. Names are matched by keyword
  (coptic/catholic/orthodox/protestant all count as christian; sunni/shia/ibadi as muslim).
- Shares are normalised to 100 because the factbook rounds. Egypt comes out 90% muslim / 10% christian, which is
  the shape the factbook publishes.

## What is missing, and why it is written down

`missing-religion.txt` lists the countries the parser could not read, with the reason. They are mostly states
with no published breakdown (Eritrea, Sudan) and the uninhabited Antarctic territories. A missing country is left
out rather than guessed; the map pipeline treats those provinces as "religion unknown" instead of inventing a
majority.

## How the provinces get their numbers

Country totals are split across a country's provinces by the map pipeline, using the population of the cities
inside each province (Natural Earth populated places) plus an area term for the countryside, then scaled so the
provinces add up to the country total from this file. The method and its inputs are recorded in
`docs/demography-method.md` once the pipeline change lands.
