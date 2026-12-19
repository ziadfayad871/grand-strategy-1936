# Satellite world map (Flutter client)

The Flutter client on `flutter-port` draws the world on a real satellite base. The map
projection, province ids, adjacency, ownership, the bridge and every game screen are the
same as before; only the rendering under and over the map changed.

## Layers, bottom to top

| # | Layer | Code | Notes |
|---|-------|------|-------|
| 1 | Bundled satellite ground | `SatelliteTerrain` (`satellite_terrain.dart`) | 2048 x 1024 NASA Blue Marble + Natural Earth relief. Always in memory. Offline and first-frame fallback. |
| 2 | Online satellite tiles | `SatelliteTileManager`, `MapPainter._paintTileLayer` | Real Esri World Imagery / Sentinel-2 XYZ tiles over the base. Progressive: each tile replaces the picture as it arrives. |
| 3 | Terrain relief | same pipeline, `TileKind.hillshade` | Esri World Hillshade (DEM-derived), blended with `BlendMode.overlay`. Toggle: **Relief**. |
| 4 | Sea zones | `SeaZoneShapes` + cached political ground | Own shade per sea province, light wash (0.18) over satellite water so shelves still show. |
| 5 | Political ownership | `MapPainter._paintFillsInto` | Owner colour at alpha 0.28 over satellite (1.0 without satellite) so the imagery stays dominant; occupier overlay at 0.35. Toggle: **Political**. |
| 6 | Borders | `CountryOutlineCache` | Country outline solid 1.35 px, province seam dashed 0.55 px. Separate toggles. |
| 7 | Labels | `MapPainter._paintLabels` | Country, sea and province names. Toggle: **Names**. |
| 8 | Units | `_paintArmies`, `_paintSeaFleets` | Existing army dots and fleet triangles. Toggle: **Units**. |
| 9 | Selection, orders, night | `_paintSelection`, `_paintOrders`, `_paintNight` | Solar terminator from the simulation clock. Toggle: **Day / night**. |

The political ground (sea wash, fills, borders) is still cached in one image per zoom
bucket; the layer flags are part of the cache key (`variant`), so a toggle rebuilds it.

## Tile pipeline (`satellite_tiles.dart`)

- **Projection.** The map is equirectangular (lon -180..180 across 2048 world pixels,
  lat 90..-90 down 1024). Tiles are Web Mercator XYZ. `TileMath` converts lat/lon to tile
  x/y. The painter cuts each tile into 6 horizontal strips and places every strip at the
  latitude its Mercator row stands for (`TileMath.tileYToLat`), so Mercator's north-south
  stretch is removed and coastlines land on the province outlines.
- **Zoom.** `TileMath.zoomForScale(scale, quality)` = `floor(log2(8 * scale))` plus the
  quality offset (-1 low, 0 medium, +1 high). The world at scale 1 asks for z3; the city
  close-up at scale 1100 asks for z13. `MapViewport.maxScale` is now 1600, so z14 city
  imagery is reachable.
- **Visible-tile selection.** Only tiles covering the viewport plus a 0-1 tile margin are
  requested. Missing tiles are queued nearest the view centre first.
- **Loading.** `dart:io HttpClient` (no new package), 8 s connect / 10-15 s request
  timeouts, at most 5 concurrent requests, 2 attempts per provider. Requests run in the
  root zone so timeouts are real wall-clock timers.
- **Errors.** A failed tile returns null, is remembered for 60 s so a dead network is not
  hammered, and the bundled base picture stays visible underneath. A tile over 2 MB is
  rejected. A corrupt disk entry is deleted and fetched again. Nothing in the tile path
  can throw into the painter.
- **Memory cache.** LRU of decoded `ui.Image`, 30 / 80 / 128 tiles for low / medium / high
  (about 7.5 / 20 / 32 MB). Evicted images are disposed.
- **Disk cache.** `<system temp>/imperium_sat_cache/<kind>/<z>/<x>/<y>.img`. On Android
  `Directory.systemTemp` is the app's cache directory. Checked before the network, so a
  phone that has seen an area plays offline with the same imagery. The layer panel shows
  the size and can clear it.
- **Quality presets.** `MapQuality.low | medium | high` set tile zoom, prefetch margin,
  cache size and concurrency. They live in `MapLayers.instance`.

## Providers and licences

| Use | Provider | URL | Top zoom | Licence / credit |
|-----|----------|-----|----------|------------------|
| Imagery (detail) | Esri World Imagery (ArcGIS Online) | `server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}` | 19 | Esri, Maxar, Earthstar Geographics, and the GIS User Community. Free with attribution for non-commercial use; **commercial distribution needs an ArcGIS Online agreement**. |
| Imagery (fallback, base) | Sentinel-2 cloudless 2020 (EOX) | `tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2020_3857/default/g/{z}/{y}/{x}.jpg` | 14 | CC BY 4.0: commercial use allowed with credit "Sentinel-2 cloudless by EOX IT Services GmbH (modified Copernicus Sentinel data 2020, CC BY 4.0)". |
| Relief | Esri World Hillshade | `server.arcgisonline.com/ArcGIS/rest/services/Elevation/World_Hillshade/MapServer/tile/{z}/{y}/{x}` | 16 | Esri, NASA, NGA, USGS (same Esri terms). |
| Offline base | NASA Blue Marble + Natural Earth II shaded relief | bundled `assets/maps/terrain-satellite.jpg` | - | Public domain (NASA / Natural Earth). |

The credit line is drawn under the map whenever the satellite map is on.

**Choosing the source.** `--dart-define=SATELLITE_SOURCE=auto|esri|eox` (default `auto`:
Esri first, Sentinel-2 as fallback where z <= 14). A release that wants no Esri
dependence builds with `SATELLITE_SOURCE=eox`, which uses only the CC BY 4.0
Sentinel-2 layer and disables the Esri hillshade layer (no imagery beyond z14 is requested).

No API key is needed for any of these endpoints. Google, Mapbox, MapTiler and other keyed
providers are not used.

## Offline behaviour

- Bundled satellite picture: always there, covers the whole planet.
- Decoded tiles: memory LRU.
- Fetched tiles: persisted on disk and reused with no network.
- Geography: province shapes, names, adjacency, sea zones and political data come from
  the bundled `.gsmap` and `sea-zones.json`; nothing geographic is fetched.
- Game state: unchanged, works offline as before.

## Province selection

A tap on the map always selects the province under the finger, at every zoom level.
The old rule that opened the country card below 1.6x is removed; the country card is
opened from the "Country" button on the province card. The 2026 map carries every
Egyptian governorate (27).

Sea zones follow the same rule: an exact land polygon wins, then an exact sea zone
polygon, and only a sliver covered by neither falls back to the nearest land within
the 22 px finger radius. A tap on water next to a coast therefore opens that sea
province instead of snapping to the closest governorate.

## Day / night (`day_night.dart`)

`solarPositionAtTick(tick)` turns the simulation clock (one tick = one hour) into a sun
declination and subsolar longitude: declination follows the game calendar (June lights
the north, December the south), the subsolar meridian moves 15 degrees west per hour.
`nightPath` traces the terminator across the map and fills the dark side; it is drawn
over the map only when **Day / night** is on. There is no separate visual clock.

## Controls on the map (`screens.dart`)

Right edge: **Layers**, **+**, **-**, and the colour modes (Political / Supply / People).
The Layers panel holds the eight switches (Satellite, Relief, Political, Country lines,
Province lines, Names, Units, Day / night), the quality selector, the tile-cache size and
a clear button. Bottom-left: the live coordinate readout, the six-level zoom name
(`Global, Continent, Country, Province, City, Close-up`), the scale bar and the imagery
credit. Zoom buttons zoom about the centre with the existing 240 ms ease.

## Files

New:
- `flutter/lib/src/map/satellite_tiles.dart` - tile math, providers, manager, caches.
- `flutter/lib/src/map/day_night.dart` - solar position and the night polygon.
- `flutter/lib/src/map/map_layers.dart` - immutable layer snapshot, quality, zoom levels, scale bar.
- `flutter/test/satellite_map_test.dart` - 18 unit tests (math, cache, failures, layers, sun).
- `flutter/test/satellite_screenshots_test.dart` - real-tile screenshot renderer (opt-in).
- `flutter/test/screenshots/*.png` - the rendered screenshots.
- `docs/satellite-map.md` - this file.

Modified:
- `flutter/lib/src/map/map_painter.dart` - tile drawing, relief blend, night overlay, layer flags, cache variant.
- `flutter/lib/src/map/map_canvas.dart` - tile requests per frame, layer/tile listeners, zoom buttons, opening camera, camera readout.
- `flutter/lib/src/map/map_view.dart` - `maxScale` 120 -> 1600 for city close-up.
- `flutter/lib/src/ui/screens.dart` - layer panel, zoom buttons, readout, scale bar, credit, tick to the canvas.
- `flutter/android/app/src/main/AndroidManifest.xml` - `INTERNET` permission for tiles.
- `flutter/test/map_hit_test_test.dart`, goldens - follow the new controls and max scale.
- `flutter/lib/src/ui/app.dart` - boots the full 2026 map (4,558 provinces, 27 Egyptian governorates) instead of the coarse 1,364-province aoc map.
- `flutter/lib/src/ui/game_controller.dart` - a save from an older map fails softly instead of blocking boot.
- `flutter/test/province_select_test.dart` - the 2026 map has all 27 governorates; a tap selects the province at world zoom and at province zoom.

## Tests and screenshots

```
cd flutter
flutter test test/satellite_map_test.dart
flutter test test/satellite_screenshots_test.dart --dart-define=SCREENSHOTS=true
flutter test test/golden_test.dart
```

The screenshot run needs network. It draws the real `MapCanvas` / `MapScreen` widgets at
the ten verification places (global, Africa, Europe with relief, Egypt, Cairo, Port Said,
political overlay, day/night, full map screen, layer panel) into `test/screenshots/`.

## Known limitations

- The bundled offline picture is 2048 x 1024 (about 18 km per pixel at the equator). Off
  an area the disk cache covers, close zoom shows that picture, not city detail.
- Building footprints and a street/railway vector layer are not added: they would need
  extra licensed vector datasets (OpenStreetMap/Geofabrik) and a vector tile renderer;
  at close zoom the real Esri imagery itself shows buildings and streets.
- No night-lights photo layer; night is the darkening terminator and its edge line.
- Seasons do not tint the imagery; snow and vegetation come from the real imagery date,
  not from a filter.
- Mobile performance was measured on the desktop test host only; run the frame counter
  (`v1.0.0` on the start screen) on the target Android phones.
- `app_test.dart` boots `ImperiumApp` and was already failing in this working tree before
  these changes; it is not caused by the map work.
