# The map data pipeline

## Sources (public domain, Natural Earth)

- `ne_10m_admin_1_states_provinces.geojson`: 4,596 admin-1 units with real outlines and real names.
- `ne_10m_populated_places.geojson`: used only to find each country's real capital point.

Both are downloaded from the Natural Earth vector repository; the manifest records the exact URLs, the
generated file's SHA-256 and the run parameters.

## What the pipeline does

1. Reads every admin-1 feature, skips Antarctica and the Spratly claim, and maps its modern country code to a
   1936 nation through `data/mappings/nations-1936.json`.
2. Simplifies each ring with Douglas-Peucker at 0.008 degrees, drops specks below 0.0005 deg², keeps at most
   60 rings per province (the largest). Points go from 1.27 million to about 428 thousand.
3. Quantizes coordinates to 1e-5 degrees and delta-encodes them as varints.
4. Rasterizes every province onto a 0.05 degree grid to work out neighbours, then repairs provinces thinner
   than a cell by testing whether their real outlines come within 0.03 degrees of each other.
5. Marks each province coastal when one of its cells touches open water.
6. Places each nation's capital in the province whose real polygon contains the real capital point, falling
   back to the largest province if the point falls outside the simplified outline.
7. Writes `world-1936.gsmap` (GSPM v1) and a manifest with counts, sizes and validation results.

## The map format (GSPM v1)

```
"GSPM" | u16 version | u16 flags | string era
i32 nationCount | i32 provinceCount | 4 x i32 world bounds (1e-5 degrees)
nations:  string tag, string name, string nameArabic, r, g, b, varint capital
provinces: byte nation, string adm1, string name, byte flags, 6 x i32 centre+bbox,
           varuint ringCount, per ring: varuint points, i32 first x/y, then varint deltas
adjacency: per province varuint degree then varuint neighbour ids
u64 FNV-1a checksum
```

Result: 4,576 provinces, 76 nations, 424k points, 2.01 MB, loads and validates with zero problems.

## Known limits, stated rather than hidden

- The geometry is modern. The 1936 borders are produced by assigning each modern admin-1 unit to a 1936
  polity. Where a 1936 border cut through what is one modern unit (Upper Silesia, Transylvania, the Polish
  corridor), the modern unit goes to one side. This is written in `docs/open-questions.md` as the main
  historical-fidelity gap, with the fix (a hand-cut border overlay for the dozen units that matter).
- Province names are the modern Natural Earth names, which is what the approved mockups show too.
- Antarctica is excluded: nobody campaigns there in 1936.
