# IMPERIUM phone UI: layout and data spec

Target file in the repo: `docs/ui-phone-spec.md`. Written 11 Dec 2026 from the desktop mockup Ziad sent
("نفس الفكرة دي بس بحاجتنا"), the simulation as it stands in `src/GrandStrategy.Sim`, and the bridge in
`src/GrandStrategy.Presentation/GameBridge.cs`. It is a spec for the build agent, not an implementation.

Renders (1560x720, landscape, RTL, Cairo):
`docs/design/phone/01-map.png`, `02-nation.png`, `03-log.png`, `04-province.png`, `05-diplomacy.png`.
The same five screens were checked at 2340x1080 (3x, 780x360 dp) and nothing reflows: every number below is
in dp, so the 3x render is the same layout at a bigger scale.

---

## 0. What the desktop mockup becomes on a phone

Ziad's call on 11 Dec: **the game opens in landscape.** Portrait looked cramped; landscape gives the width
to keep a panel open next to the map, which is what the desktop mockup already does.

**The app locks landscape.** `MainActivity` sets `RequestedOrientation = ScreenOrientation.Landscape`
(`SensorLandscape` if it should follow the phone's two landscape positions). No screen has to survive
portrait: no portrait layout, no rotation listener, no re-layout on rotate.

On 780 x 360 dp the mockup maps almost one to one, so the layout is re-decided for landscape rather than the
portrait one rotated:

| mockup panel | phone surface | how it opens |
|---|---|---|
| top bar (numbers, date, turn, speed) | **top bar**, one full-width row | never closes |
| left nation panel | **right drawer** (the start side in RTL) | tab `الدولة` |
| right notifications + events column | **left drawer** (the end side) | tab `السجل` |
| bottom province panel | **right drawer** | tap a province on the map |
| diplomacy list + action list | **full screen** | tab `الدبلوماسية` |
| quote panel, mini-map | dropped (no data, no room) | - |

The rule from the mockup survives: **the map is the screen.** The chrome floats over it, and a drawer covers
one side of it, never the middle. Because the scarce axis is now vertical, panels are side drawers and the
bottom bar is a thin strip instead of a tall tab bar.

---

## 1. Layout grid

- Reference frame **780 x 360 dp** (1560x720 @2x, 2340x1080 @3x). Everything below is dp.
- Base unit 4; spacing steps **4 / 8 / 12 / 16**; drawer padding 12 (10 top/bottom); bar padding 12.
- Minimum touch target **44 x 44** (the 26 dp close button keeps a 44 dp hit area via padding).
- Top bar: height **44**, one row, inset 8 from top/right/left: flag 26x17, name 16/700, five stat cells
  sharing the middle, date block, pause 30x28, speed chip.
- Bottom bar: height **44**, inset 8 from bottom/right/left, four equal tabs laid out horizontally
  (icon 18 next to a 12 label).
- Map band: the strip between the bars, y **52..308**, full bleed and underneath both bars.
- Drawers: `top: 60; bottom: 60` so height is **240**; right drawer **300** wide, left drawer **334**;
  inset 8 from its edge; 2 dp ink border; radius 12.
- Safe areas: in landscape the notch is on a short side, so the bars inset from
  `max(8px, env(safe-area-inset-left))` / `-right` instead of top/bottom. The app is fullscreen
  (`Theme.NoTitleBar.Fullscreen`), so nothing else moves.
- Scrim behind a drawer: flat `rgba(56,52,42,.26)`. Deliberately lighter than portrait: with a drawer on one
  side the map is still the subject, so it is a dim, not a curtain. **The top bar is drawn above the scrim**,
  so numbers and clock stay readable. Nothing else is above it.
- Map: full-bleed canvas at z-index 0, behind every bar and drawer. The chrome never resizes the canvas;
  a drawer pans nothing.

---

## 2. Colour tokens

The approved map palette, extended by three tokens that only exist because the mockup needs deltas and
chips. No other colours, no gradients, no opacity tricks beyond the scrim.

| token | value | use |
|---|---|---|
| `--paper` | `#F6EEDC` | every surface: bars, drawers, sheets, buttons |
| `--paper2` | `#EFE2C4` | pressed/selected fill, army row fill |
| `--ink` | `#38342A` | text, 1.5-2 dp borders, icons |
| `--ink2` | `rgba(56,52,42,.75)` | labels, dates, secondary text (4.6:1 on paper) |
| `--line` | `rgba(56,52,42,.26)` | hairline dividers, 1 dp |
| `--gold` | `#D9A33C` | primary action fill, stability meter, player outline on the map, active tab underline |
| `--warning` | `#A8442F` | war chip, exhaustion meter, rejected-command toast, "أعلن حرب" |
| `--good` | `#4F6B3B` | positive delta only |
| `--sea` | `#C6D6D5` | sea on the map, app background behind everything |
| `--sand` | `#E2CD9A` | reserved (disabled fill on the map legend) |
| `--scrim` | `rgba(56,52,42,.26)` | drawer backdrop |

Nation fills on the map come from the map file (`NationDefinition.Red/Green/Blue`), unchanged. The player's
own border is stroked in `--gold` at 2.2 dp so a nation that shares a colour with a neighbour (Egypt and
Sudan are both `#d3c4a3`) still reads as yours.

---

## 3. Type scale

Font: **Cairo**, bundled. The repo currently ships only `web/fonts/Cairo-Regular.ttf`; the spec needs
**Cairo-Bold (700)** and **Cairo-SemiBold (600)** added next to it. Fallback `system-ui, sans-serif`.

| role | size / weight / line-height |
|---|---|
| screen title (drawer / diplomacy header) | 16.5-17 / 700 |
| hero number (treasury in the nation drawer) | 23 / 700 |
| stat value (top bar) | 14 / 700 |
| row value | 13 / 700 |
| row label | 11.5 / 400, `--ink2` |
| body / feed text | 12-12.5 / 600 |
| button label | 11-12 / 600 |
| nation name on the map | 11 / 600 (`--ink` at 72%), player 13.5 / 700 |
| nation name in the diplomacy table | 13 / 600 |
| caption: stat label, chip, delta, sub-line | 9-10 / 400-700 |

Landscape buys width, not height: the type scale is one step smaller than it would be in portrait because
the same 360 dp of height now carries two bars, a 240 dp drawer and the map between them. Do not shrink
further; 11 dp is the floor for a label.

Every number the player reads goes through the existing `digits()` helper (Arabic-Indic) and the existing
`number()` helper for signed values, which already wraps a minus in `<bdi dir="ltr">`. Deltas must use the
same isolate or the sign jumps to the wrong side of the number in an RTL line.

---

## 4. Data: every number, and where it comes from

All fields exist today in the `state` payload of `GameBridge.StatePayload()`; nothing here is invented.

| UI slot | Arabic label | bridge field | source |
|---|---|---|---|
| treasury | `خزينة` | `state.player.treasury` | `NationState.Treasury` |
| soldiers | `جنود` | `state.player.manpower` (thousands) | `NationState.Manpower` |
| provinces | `ولايات` | `state.player.provinces` | counted in `StatePayload()` |
| stability | `استقرار` | `state.player.stability` (0..100) | `NationState.Stability` |
| war exhaustion | `إنهاك` | `state.player.exhaustion` (0..100) | `NationState.WarExhaustion` |
| reputation | `السمعة` | `state.player.reputation` (0..1) | `NationState.ReputationScore()`, shown as a percent |
| resentment per nation | `غضب` | `state.grievances[i]` (0..255) **to be added** | `NationState.Grievances[]` |
| nation count | - | `boot.nations.length` | `Boot()` skips nations with no provinces |
| date | - | `state.date` | `ArabicText.DateAt(world.Tick)` |
| turn counter | `الدورة` | `state.tick` | `WorldState.Tick` (one tick = one game hour) |
| clock | - | `state.isoDate` hours | `GameTime.FormatIso` |
| speed | `السرعة` | `state.speed` (1..5) | `WorldState.Speed` |
| paused / running | - | `state.paused`, `state.running` | `WorldState.Paused` |
| at war | `في حرب معاك` | `state.atWar[]` (tags) | `NationState.AtWarWith` |
| allies | `حلفاءك` | `state.allies[]` (tags) | `NationState.Allies` |
| province panel | - | `selectprovince` -> `panel.lines`, `panel.actions`, `panel.memory` | `ProvincePanel()` |
| armies | - | `state.armies[]` (id, province, strength, morale, mine) | `StatePayload()` |
| campaign log | `سجل الحملة` | `book` -> `text` | `CampaignBook.Build`, lines already formatted `• <date>: <text>` |
| absence report | `تقرير الغياب` | `catchup` -> `report` | `CatchUpRunner.Run` |
| campaign score | `حساب الحملة` | `score` -> `rows[]` | `GameBridge.Score()` |
| rejected order | toast | `state.message` | `_lastMessage` / `OutcomeText()` |
| flags | - | `GS.flagUrl(tag)` | bundled flags |

Deltas (`+٦`): **the bridge does not send them.** Compute them in `app.js`: keep the previous payload,
and when `state.isoDate` crosses a new game day, diff treasury / manpower / provinces / stability /
exhaustion and show the difference for that cell. If the value did not change, show no delta (never `+٠`).
Label the treasury delta `اليوم` ("today"). This needs no simulation change.

Sample values in the renders (tick 175, day 8 of January 2026) are for layout only. Real starting values are
`StartingTreasury = 120`, `StartingManpower = 60`, `Stability = 70`, `WarExhaustion = 0`, and Egypt owns
27 provinces in the 2026 scenario.

---

## 5. Slots in the mockup with no data behind them: do not draw them

These are in the reference screen and must **not** appear, because nothing in the simulation feeds them:

- **Government, religion, technology level** (nation panel). `NationState` has none of these.
- **Nation population.** Only `ProvinceState.Population` exists (thousands, per province); a nation total
  would be a UI-side sum of a number the sim never uses as a nation figure. Leave it out rather than sum it.
- **Food / industry / science resources and their per-turn income.** No resource system exists; only
  treasury (income = `TaxIncomePerWealth * wealth`, applied monthly) and manpower.
- **Buildings grid** (6 icons in the mockup). No building model.
- **Province actions build / improve / invest.** Not commands.
- **Diplomacy actions trade agreement / send gift / send diplomat.** Not commands. The real ones are
  `war`, `peace`, `alliance`, `spy` (all nation-level) and `recruit`, `move` (province-level).
- ~~A per-nation relation number.~~ **Decided:** the diplomacy row shows it. `NationState.Grievances[]`
  already holds one byte per nation (0..255, raised by attacks and broken treaties, decays only with time).
  It needs one additive line in `StatePayload()`:
  `{ "grievances", Enumerable.Range(0, world.Nations.Length).Select(i => (int)player.Grievances[i]).ToList() }`
  The province count stays as secondary text under the nation name. Until that field ships the render's
  values are sample numbers, not invented data: the sim already tracks them.
- **Notifications with "2 days ago".** There is no notification store. The log drawer is the campaign book's
  dated lines plus, when the player has been away, the catch-up report items. Relative times are not shown;
  every line carries its game date.
- **Province picture.** No art pipeline per province.
- **Mini-map, quote panel.** Dropped for room.

---

## 6. Components

**Top bar** (`#top`) — one paper card, 2 dp ink border, radius 12, inset 8, **height 44, a single row**.
Right to left: flag 26x17, nation name 16/700, then five stat cells sharing the rest of the width, then the
date block separated by a 1 dp rule (`٨ يناير ٢٠٢٦` 11.5/600 over `الدورة ١٧٥ · ٠٧:٠٠` 9 `--ink2`), then the
pause button 30x28 and the speed chip `السرعة ٢` (10.5/600, the digit at 13/700, two of three gold bars lit).
Cell = value 14/700 with its delta after it at 8/700, over a label 9 `--ink2`; cells are separated by 1 dp
`--line` rules that stop 3 dp from top and bottom. Landscape does not constrain this row, so nothing here is
abbreviated. Repaints only when the payload changes.

**Bottom bar** (`#bottom`) — **height 44**, four equal tabs, icon 18 beside a 12 label on one line (not
stacked: stacking is what made the portrait bar 54 dp), active tab in ink bold with a 22x2 `--gold`
underline 2 dp from the bottom. Tabs: `الدولة`, `الدبلوماسية`, `السجل`, `القائمة`.

**Drawer** — right side for nation and province (the start side in RTL), left side for the log.
Header row: flag 30x20, title 16.5/700 over a 10 `--ink2` subtitle, close 26x26 at the far end.
Body scrolls internally; the drawer never grows. Close: tap ✕ or tap the scrim. **No swipe-to-dismiss**:
a vertical swipe on a 240 dp drawer fights the map pan underneath.

**Row** — 27-29 dp min height, 1 dp `--line` bottom border, label at the start in 11.5 `--ink2`, value at the
end in 13/700. A row carrying a meter (`.row.m`) adds 9 dp of padding-bottom and draws its 5 dp meter along
the bottom edge.

**Cell** (province grid) — **three columns** in landscape (the portrait version had two), label 9.5 `--ink2`
over value 12.5/700, 1 dp bottom rule.

**Chip** — 9.5/700, radius 5, 2x7 padding, 1 dp border: `حرب` (warning), `تحالف` (gold + 16% tint),
`محايد` (line + `--ink2`).

**Meter** — 5 dp tall, radius 3, track `rgba(56,52,42,.14)`, fill `--gold` (stability) or `--warning`
(exhaustion), filling from the right in RTL.

**Button** — 40 dp min height, 1.5 dp ink border, radius 9, 12/600. Inside a drawer: `sm` = 29 dp, radius 8,
11/600. Variants: paper, `gold` primary, `warn` (warning border + text), `off` (opacity .38, no pointer
events). Province actions go three across, two rows.

**Grievance bar** (diplomacy only) — the same number as the `غضب` column, drawn as a 6 dp track filling
right-to-left to `value / 255`: `--warning` at war, `--gold` allied, ink at 45% otherwise. It exists because
landscape leaves about 400 dp of dead space in a four-column table; the number stays the source of truth and
the bar is only a second read of it.

**Feed row** — one line of text 12.5/600, 1 dp bottom rule. The date is not repeated per line in the day view
(the drawer subtitle carries it); in the campaign view it sits under the text at 9 `--ink2`.

**Army badge on the map** — 19 dp circle, paper fill, 1.7 dp stroke (`--gold` yours, ink 60% foreign), the
strength inside at 9.5/700. Its radius is divided by the map zoom so it stays 19 dp on screen at any scale.

**Toast** — paper card, 1.5 dp `--warning` border, radius 9, 11.5 `--warning`, 300 wide, 8 from the right
edge, 8 above the bottom bar. Shows `state.message` when an order was rejected; clears on the next accepted
order.

**Compass** — 26 dp rose at the bottom-left of the map band, 22 dp above the bottom bar. Flat strokes only.

---

## 7. The five screens

### S1 main map (always the entry state)
Map canvas + top bar + bottom bar. The visible map band is 780 x 256 dp, so the projection is a **wide
slice** of the region (the render covers about 0 to 60 E by 21 to 38 N) rather than the tall strip a portrait
phone would show. That is the game's default zoom; the render's province borders are the faint end of the
fade rule below, exactly what that scale should produce.

**Provinces on the map.** The map is a canvas of provinces, not of nations. Every province is filled with its
owner's nation colour and bordered with the same colour darkened by 30% ink, 0.7 dp at 80% opacity, so a
country reads as one shape with internal lines. Country outlines stay on top in ink at 50% (1 dp). The
player's nation keeps its 2 dp gold edge.

The borders fade with zoom: below `scale` 1.6 (whole-region view) province borders are not drawn at all and
the nation fill alone carries the map; from 1.6 to 2.4 they fade in linearly; above 2.4 they are at full
strength. Thresholds are in the renderer's own scale units, so tune them once against the real map file.
Draw the fade by skipping the stroke pass below the threshold, never by setting opacity per province per
frame: one pass over 4,571 provinces per tick is what the performance work is trying to remove.

Two render rules that are easy to get wrong and cost a whole pass:
- **Fill, then stroke.** A province's border cannot be drawn with its fill: the neighbouring polygon paints
  over half of every 0.7 dp stroke and the map turns into a washed-out mess. Fill every province in one
  pass, then stroke every province in a second pass with `fill="none"`.
- **The selected province is drawn last**, after every other province and after the nation outlines, or the
  same overpainting eats its outline.

**Selection.** A tap selects the province under the finger, not the nation: `pick()` already returns a
province id, so `selectprovince` is the only call. The selected province is filled with its nation colour
mixed 34% toward `--gold` and stroked `--gold` at 2.6 dp. That is the "lifted" state; no shadow, no scale
transform. The gold wash matters: a paper-toned wash disappears next to Egypt's own beige, and at the
Egypt-Libya border the selection's gold outline runs parallel to the player's gold nation outline, so the
fill is what tells them apart.

Nation names are drawn **on the canvas**, not in DOM: 11/600 in `--ink` at 72% with a 2.4 dp paper stroke
behind the glyphs so a name stays readable over any nation fill; the player's own name is 13.5/700 in full
ink. Sea names (`البحر المتوسط`) are 10/600 in a muted sea ink, letter-spaced. Labels are skipped, not
shrunk, when they would fall outside the map band or collide with a bigger neighbour; the render carries
twelve. Army badges as in §6. Toast when a command was rejected.

### S2 nation drawer (`الدولة`)
Right drawer, 300 x 240. Header: flag 30x20, `مصر`, subtitle `انت بتلعب بيها · ٢٧ ولاية`.
Hero: treasury 23/700 with the day's delta in `--good` (`+٦ اليوم`).
Then a **two-column grid of six rows** (three rows of two): `الولايات` `٢٧` / `الجنود` `٦٠ ألف`;
`الاستقرار` `٦٨` + gold meter / `إنهاك الحرب` `١٢` + warning meter; `السمعة` `٩٤٪` / `الضرايب` `٣٠٪`.
Then three small buttons in one row: `كتاب الحملة`, `حساب الحملة`, `احفظ الحملة` (the last calls `save`).
While this drawer is open the map is panned about 120 dp to the left, so the player's own country is not the
one thing hidden behind its own panel.

### S3 campaign log drawer (`السجل`)
Left drawer, 334 x 240. Header `سجل الحملة`, subtitle `<date> · آخر يوم` in the day view.
A four-cell strip from the book header, equal cells separated by 1 dp rules: `٣ حروب`, `٢ ولايات`,
`٩ معارك`, `٠ عهود` (value 14/700 over label 10 `--ink2`).
One row: `كنت بعيد ٩ ساعات` with the link `تقرير الغياب` (only when a catch-up report exists).
A two-segment control, `آخر يوم` active by default, `الحملة كلها` the other: both views come from the same
`book` call, so this is a display choice and not a second request. In the day view the date is not repeated
on every line (the subtitle carries it) and the feed is that day's lines only, three of them in a 240 dp
drawer; in the campaign view every line carries its own date under the text and the body scrolls. The book is
already capped at 80 lines by `EventProse.Digest`, so the campaign view needs no paging.
Empty state: `لم يحدث شيء يستحق التدوين في هذه الفترة.` (already produced by `CampaignBook`).

### S4 province drawer (tap a province)
Right drawer, 300 x 240. Header: flag, province name from `panel.title`, subtitle `<owner> · عليها جيش`
when an army stands there.
While this drawer is open the map zooms to about 2.2x on the province and pans it into the free part of the
screen. That zoom is also what puts the province borders at full strength (the §S1 fade rule), so the drawer
and the map agree: a province panel is a zoomed state. The selected province keeps its gold wash and the
army badge sits on it.
Grid of six cells, **three columns by two rows**: `المالك`, `سكان`, `ثروة`, `تحصين`, `إمداد`, `قلاقل`
from `panel.lines`. `السيطرة` is a seventh cell **only when the controller differs from the owner**.
Army row: `جيش ليبيا · ٤ ألف · روح ٧٢`, with the `ذاكرة الولاية ‹` link at its end (count from `panel.memory`).
Actions, three across and two rows, in the order the bridge sends them: `حرّك جيش` (gold when enabled),
`اعرض سلام`, `تحالف`, `جنّد جيش`, `جواسيس` (+ `٥٠` treasury hint), `أعلن حرب` (warning). Disabled ones keep
their place.

### S5 diplomacy screen (`الدبلوماسية`)
Full screen on paper, its own header (`الدبلوماسية`, `٢٣٥ دولة`, close), the bottom bar with
`الدبلوماسية` active.
Landscape turns the portrait card list into a **table**: one header row (`الدولة`, `الولايات`, `غضب`,
`العلاقة`) and 28 dp rows, seven visible, the list scrolls.
Row: flag 20x13, name 13/600, the grievance bar, `<n> ولاية` 10 `--ink2`, the grievance number 12.5/700,
and the relation chip at the end.
Order: wars first, then allies, then everyone else by grievance descending. The three section headers the
portrait version used (`في حرب معاك`, `حلفاءك`, `بقية العالم`) are dropped in landscape: they cost 57 dp of a
240 dp body, and the chip plus the order carry the same information.
The header count and the footer `كل الدول · ٢٣٥ ‹` must both use `boot.nations.length` (235 in the 2026
scenario), never two hand-written numbers.
Tap a row: opens the nation action sheet (title = nation, then `أعلن حرب`, `اعرض سلام`, `تحالف`, `جواسيس`,
each enabled per the same rules as `ProvincePanel`). All four take a `tag`, so no province is needed.

---

## 8. Interaction map

| gesture | result |
|---|---|
| tap province on map | `selectprovince` -> S4 opens |
| tap army badge | `selectarmy` -> army sheet (strength, morale, supply, position, march progress) |
| drag on map | pan; pinch | zoom (existing handlers, unchanged) |
| tap tab `الدولة` | S2 |
| tap tab `الدبلوماسية` | S5 |
| tap tab `السجل` | S3 (calls `book`, and `catchup` if the app knows the player was away) |
| tap tab `القائمة` | menu sheet: `تقرير الغياب`, `ليه هجم عليّ؟`, `كتاب الحملة`, `حساب الحملة`, `احفظ الحملة` |
| tap pause | `pause` / `resume`; the button glyph swaps to the play triangle |
| tap `السرعة ٢` | speed sheet: five segments ١..٥, tap one -> `speed` |
| tap an action | run the bridge call, then re-render the panel; a rejection surfaces as the toast |
| tap scrim / tap ✕ | drawer closes, map keeps its pan/zoom |
| tap the open drawer's tab again | drawer closes (the tab is a toggle) |
| back button | closes the top-most drawer, then S5, then nothing |

Ordering rule: **only one drawer at a time, and the two sides are exclusive.** Opening the log while the
nation drawer is open closes the nation drawer first: two 300 dp drawers would leave 180 dp of map and the
screen would stop being a map. Opening a sheet from inside a screen (a nation action sheet from S5)
replaces that screen's content, it does not stack.

Pan rule: the map pans under a drawer, it does not shrink. When a drawer opens, pan the map by half the
drawer's width in the opposite direction (S2: 120 dp left) so the thing the drawer is about stays visible.

---

## 9. Performance rules (must hold while the perf work is in flight)

- No `filter: blur`, no `backdrop-filter`, no `box-shadow`, no `text-shadow`, no gradients anywhere in the
  chrome. Flat fills, 1-2 dp strokes, radius <= 14.
- The map stays a canvas; the chrome is DOM on top. Never repaint the map because a drawer or sheet opened.
- Drawers animate with `transform: translateX()` only, 160 ms, `will-change: transform` only while moving.
  Nothing animates width or the map's layout box.
- Text updates: build each bar once, then set `textContent` on the specific nodes. No `innerHTML` on a tick.
- The stat strip and the date repaint at most once per state payload, which is already throttled by
  `markInteraction()`.
- The log drawer renders the book once on open, not per tick.

---

## 10. Files to touch

- `web/index.html`: add the single-row top bar, the 44 dp bottom bar, and two drawer hosts
  (`#drawer-start` for nation/province, `#drawer-end` for the log) plus the diplomacy screen.
- `web/styles.css`: the tokens and components above. The current `--paper/--ink/--gold/--warning/--sea/--sand`
  tokens already match; add `--paper2`, `--ink2`, `--line`, `--good`, `--scrim`.
- `web/app.js`: `renderTopBar(state)`, `renderStats(state, deltas)`, `openNationDrawer()`, `openLogDrawer()`,
  `openProvinceDrawer(panel)`, `openDiplomacy()`, `openSpeedSheet()`, `toast(message)`, and
  `lockLandscape()` (a no-op on the web, the real lock is in `MainActivity`).
  Keep `digits()` and `number()`.
- `android/GrandStrategy.Android/MainActivity.cs`: `RequestedOrientation = ScreenOrientation.SensorLandscape`,
  and the WebView re-measures on the first layout so the 780x360 dp frame is right before the first paint.
- `web/fonts/`: add **Cairo-Bold.ttf** and **Cairo-SemiBold.ttf** next to the existing `Cairo-Regular.ttf`;
  the type scale in §3 assumes both weights, and `@font-face` needs one rule per weight or the browser
  synthesises a bold that looks wrong in Arabic.
- `web/bridge.js`: unchanged (except the optional `grievances` field if that is added).
- No simulation change is required for anything in this spec.

---

## 11. Decisions already taken

Settled with Ziad on 11 Dec, so the build agent does not have to ask again:

1. **Orientation**: landscape, locked. No portrait layout.
2. **The log**: opens on the last game day, with a two-segment control to expand it to the whole campaign
   book. Both views come from the same `book` call.
3. **The relation number**: the diplomacy row shows `NationState.Grievances[]` as `غضب` (0..255), with the
   province count as secondary text. It needs one additive field on the bridge:
   `"grievances": [player.Grievances[i] for i in nations]` in `StatePayload()`. No simulation change.
4. **Deltas**: one game day, diffed at the day boundary in `app.js`, shown only when the value changed.
5. **Provinces on the map**: drawn inside every nation, fading with zoom, and a tap selects the province.
