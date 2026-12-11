# IMPERIUM phone UI: layout and data spec

Target file in the repo: `docs/ui-phone-spec.md`. Written 11 Dec 2026 from the desktop mockup Ziad sent
("نفس الفكرة دي بس بحاجتنا"), the simulation as it stands in `src/GrandStrategy.Sim`, and the bridge in
`src/GrandStrategy.Presentation/GameBridge.cs`. It is a spec for the build agent, not an implementation.

Renders (720x1560, portrait, RTL, Cairo):
`docs/design/phone/01-map.png`, `02-nation.png`, `03-log.png`, `04-province.png`, `05-diplomacy.png`.

---

## 0. What the desktop mockup becomes on a phone

The reference screen keeps five panels open at once. On a 360 dp portrait screen that is impossible, so each
panel becomes a surface that opens on tap and closes with a swipe. The information hierarchy is kept exactly;
the arrangement is not.

| mockup panel | phone surface | how it opens |
|---|---|---|
| top bar (numbers, date, turn, speed) | **top bar**, always visible | never closes |
| left nation panel | **nation sheet** | tab `الدولة` |
| diplomacy list + action list | **diplomacy screen** | tab `الدبلوماسية` |
| right notifications + events column | **campaign log sheet** | tab `السجل` |
| bottom province panel | **province sheet** | tap a province on the map |
| quote panel, mini-map | dropped (no data, no room) | - |

One rule that follows from the mockup: **the map is the screen.** The chrome floats over it in two
8 dp-inset bars; everything else is a sheet that covers the lower part of the map and never the whole screen.

---

## 1. Layout grid

- Reference frame: **360 x 780 dp** (Galaxy A-series: 720x1560 @2x, 1080x2340 @3x). Everything below is dp.
- Base unit 4 dp; spacing steps **4 / 8 / 12 / 16**; sheet inner padding 12; bar inner padding 10.
- Minimum touch target **44 x 44** (the 28 dp close button keeps a 44 dp hit area via padding).
- Safe areas: the top bar sits at `max(8px, env(safe-area-inset-top))`; the bottom bar at
  `max(8px, env(safe-area-inset-bottom))`. The app is fullscreen (`Theme.NoTitleBar.Fullscreen`), so on a
  cutout phone the top bar must clear the notch.
- Top bar: height **78** (26 name row + 44 stat strip + 8 padding), inset 8 from top/right/left.
- Bottom bar: height **54**, inset 8 from bottom/right/left, 4 equal tabs.
- Sheets: anchored to the bottom, **height = content** (no fixed detent), capped at `calc(100% - 96px)` so
  the top bar always stays visible. Radius 14 on the top corners only, 2.5 dp ink top border.
- Scrim behind a sheet: flat `rgba(56,52,42,.42)`. **The top bar is drawn above the scrim**, so the numbers
  and the clock stay readable while a sheet is open. Nothing else is above it.
- Map: full-bleed canvas at z-index 0, behind every bar and sheet. The chrome never resizes the canvas.

---

## 2. Colour tokens

The approved map palette, extended by three tokens that only exist because the mockup needs deltas and
chips. No other colours, no gradients, no opacity tricks beyond the scrim.

| token | value | use |
|---|---|---|
| `--paper` | `#F6EEDC` | every surface: bars, sheets, buttons |
| `--paper2` | `#EFE2C4` | pressed/selected fill, army row fill |
| `--ink` | `#38342A` | text, 1.5-2 dp borders, icons |
| `--ink2` | `rgba(56,52,42,.75)` | labels, dates, secondary text (4.6:1 on paper) |
| `--line` | `rgba(56,52,42,.26)` | hairline dividers, 1 dp |
| `--gold` | `#D9A33C` | primary action fill, stability meter, player outline on the map, active tab underline |
| `--warning` | `#A8442F` | war chip, exhaustion meter, rejected-command toast, "أعلن حرب" |
| `--good` | `#4F6B3B` | positive delta only |
| `--sea` | `#C6D6D5` | sea on the map, app background behind everything |
| `--sand` | `#E2CD9A` | reserved (disabled fill on the map legend) |
| `--scrim` | `rgba(56,52,42,.42)` | sheet backdrop |

Nation fills on the map come from the map file (`NationDefinition.Red/Green/Blue`), unchanged. The player's
own border is stroked in `--gold` at 2.2 dp so a nation that shares a colour with a neighbour (Egypt and
Sudan are both `#d3c4a3`) still reads as yours.

---

## 3. Type scale

Font: **Cairo**, bundled. The repo currently ships only `web/fonts/Cairo-Regular.ttf`; the spec needs
**Cairo-Bold (700)** and **Cairo-SemiBold (600)** added next to it. Fallback `system-ui, sans-serif`.

| role | size / weight / line-height |
|---|---|
| sheet title | 19 / 700 / 1.2 |
| screen title (diplomacy header) | 17 / 700 |
| hero number (treasury in the nation sheet) | 25 / 700 |
| stat value (top bar) | 15 / 700 |
| row value | 14 / 700 |
| row label | 12.5 / 400, `--ink2` |
| body / feed text | 12.5 / 600 |
| button label | 12.5 / 600 |
| nation name on the map | 11 / 600 (`--ink` at 72%), player 13 / 700 |
| caption: stat label, chip, delta, date under a feed line | 9.5 / 400-700 |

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
- **A per-nation relation number.** `NationState.Grievances[]` holds one byte per nation but is not on the
  bridge. The diplomacy row therefore shows the province count (real) where the mockup shows the relation
  value. If the build agent wants the real thing, one additive field is enough:
  `"grievances": [player.Grievances[i] for i in nations]` in `StatePayload()`, and the row swaps its number.
- **Notifications with "2 days ago".** There is no notification store. The log sheet is the campaign book's
  dated lines plus, when the player has been away, the catch-up report items. Relative times are not shown;
  every line carries its game date.
- **Province picture.** No art pipeline per province.
- **Mini-map, quote panel.** Dropped for room.

---

## 6. Components

**Top bar** (`#top`) — one paper card, 2 dp ink border, radius 12, inset 8.
Row 1 (26 dp): flag 24x16, nation name 15/700, then `margin-inline-start:auto` pushes the date block left:
date 12/600 over `الدورة ١٧٥ · ٠٧:٠٠` 9.5 in `--ink2`; then the two controls: pause 30x26 (1.5 dp ink border,
radius 7) and speed `السرعة ٢` (same border, 11/600 with the digit at 13/700).
Row 2 (44 dp): five stat cells, equal width, separated by 1 dp `--line` vertical rules that stop 9 dp from
the top and bottom. Cell = value 15/700 (with a delta in 8.5/700 after it) over label 9.5 `--ink2`.
The whole bar repaints only when the payload changes; no animation.

**Bottom bar** (`#bottom`) — four tabs, icon 19 dp above a 9.5 label, active tab gets `--ink` bold plus a
16x2 `--gold` underline 5 dp from the bottom. Tabs: `الدولة`, `الدبلوماسية`, `السجل`, `القائمة`.

**Sheet** — grab handle 34x4 at 22% ink, header row (flag 38x25 / title / subtitle / close), body.
Close: tap ✕, tap the scrim, or swipe the handle down more than 64 dp.

**Row** — 36 dp min height, 4 dp vertical padding, 1 dp `--line` bottom border, label at the start side in
12.5 `--ink2`, value at the end side in 14/700.

**Cell** (province grid) — label 10 `--ink2` over value 13.5/700, 1 dp bottom rule; two columns, 10 dp gutter.

**Chip** — 9.5/700, radius 5, 2x6 padding, 1 dp border: `حرب` (warning), `تحالف` (gold, tint 16%),
`محايد` (line, ink2).

**Meter** — 6 dp tall, radius 3, track `rgba(56,52,42,.14)`, fill `--gold` (stability) or `--warning`
(exhaustion), fills from the right in RTL.

**Button** — 40 dp min height, 1.5 dp ink border, radius 9, 12.5/600. Variants: default paper, `gold`
primary, `warn` (warning border + text), `off` (opacity .4, no pointer events).

**Feed row** — text 12.5/600 on one line, game date 9.5 `--ink2` underneath, 1 dp bottom rule.

**Army badge on the map** — 20 dp circle, paper fill, 1.8 dp stroke: `--gold` for your armies, ink at 60%
for foreign ones, with the strength in thousands inside at 10/700.

**Toast** — paper card, 1.5 dp `--warning` border, radius 9, 11.5 `--warning`, sits 70 dp from the bottom
(above the bottom bar). Shows `state.message` when an order was rejected; disappears on the next accepted
order.

**Compass** — 28 dp rose, bottom-left of the map, 12 dp above the bottom bar. Flat strokes only.

---

## 7. The five screens

### S1 main map (always the entry state)
Map canvas + top bar + bottom bar. Nation names are drawn **on the canvas**, not in DOM: 11/600 in
`--ink` at 72% with a 2.4 dp paper stroke behind the glyphs so a name stays readable over any nation colour;
the player's own name is 13/700 in full ink. Army badges as above. Toast when a command was rejected.
Labels to draw: the player's nation plus every nation with a visible province, skipping any whose label
would collide with a bigger neighbour.

### S2 nation sheet (`الدولة`)
Flag 38x25, title = `player.nameArabic`, subtitle `انت بتلعب بيها · ٢٧ ولاية`.
Hero: treasury 25/700 with the day's delta. Then rows: `الولايات`, `الجنود` (`٦٠ ألف`), `الاستقرار`
`٦٨ / ١٠٠` + gold meter, `إنهاك الحرب` `١٢ / ١٠٠` + warning meter, `السمعة` `٩٤٪`.
Then three small buttons: `كتاب الحملة`, `حساب الحملة`, `احفظ الحملة` (the last one calls `save`).

### S3 campaign log sheet (`السجل`)
Title `سجل الحملة`, subtitle `من ١ يناير ٢٠٢٦ لحد دلوقتي`.
A four-cell strip from the book header: `حروب`, `ولايات`, `معارك`, `عهود`.
One row: `كنت بعيد ٩ ساعات` with a link `تقرير الغياب` (only when a catch-up report exists).
Then the feed: the book's lines, each `• <date>: <text>` split into text + date, newest first.
Empty state: `لم يحدث شيء يستحق التدوين في هذه الفترة.` (already produced by `CampaignBook`).

### S4 province sheet (tap a province)
Title = province name from `panel.title`, flag and owner from `panel.ownerTag`, subtitle
`<owner> · عليها جيش` when an army stands there.
Grid of six cells built from `panel.lines`: `المالك`, `سكان`, `ثروة`, `تحصين`, `إمداد`, `قلاقل`.
`السيطرة` is shown as a seventh cell **only when the controller differs from the owner** (occupied land).
Army row for each army in `panel.actions`' province: `جيش <nation> · ٤ ألف · روح ٧٢`.
Actions, two columns, in the order the bridge sends them: `حرّك جيش` (gold when enabled), `اعرض سلام`,
`تحالف`, `جواسيس` (+ `٥٠` treasury hint), `جنّد جيش`, `أعلن حرب` (warning). Disabled ones keep their place.
Footer row `ذاكرة الولاية` with the count from `panel.memory`.

### S5 diplomacy screen (`الدبلوماسية`)
A full screen on paper, its own header (`الدبلوماسية`, `٢٣٥ دولة`, close), the bottom bar with
`الدبلوماسية` active. Three sections in this order, each with a rule and a title:
`في حرب معاك` (from `state.atWar`), `حلفاءك` (from `state.allies`), `بقية العالم` (every other nation,
from `boot`/map nations, sorted by province count).
Row: flag 20x13, name 13.5/600, `<n> ولاية` 10 `--ink2`, chip `حرب` / `تحالف` / `محايد`.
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
| swipe sheet down > 64 dp / tap scrim / tap ✕ | sheet closes, map keeps its pan/zoom |
| back button | closes the top-most sheet, then S5, then nothing |

Ordering rule: only one sheet at a time. Opening a sheet from inside a sheet (a nation action sheet from
S5) replaces the sheet content, it does not stack.

---

## 9. Performance rules (must hold while the perf work is in flight)

- No `filter: blur`, no `backdrop-filter`, no `box-shadow`, no `text-shadow`, no gradients anywhere in the
  chrome. Flat fills, 1-2 dp strokes, radius <= 14.
- The map stays a canvas; the chrome is DOM on top. Never repaint the map because a sheet opened.
- Sheets animate with `transform: translateY()` only, 160 ms, and `will-change: transform` only while moving.
- Text updates: build each bar once, then set `textContent` on the specific nodes. No `innerHTML` on a tick.
- The stat strip and the date repaint at most once per state payload, which is already throttled by
  `markInteraction()`.
- The log sheet renders the book once on open, not per tick.

---

## 10. Files to touch

- `web/index.html`: add the top bar (name row + stat strip), the bottom bar, and the three sheets as
  containers. Keep `#sheet` as the generic sheet host.
- `web/styles.css`: the tokens and components above. The current `--paper/--ink/--gold/--warning/--sea/--sand`
  tokens already match; add `--paper2`, `--ink2`, `--line`, `--good`, `--scrim`.
- `web/app.js`: `renderTopBar(state)`, `renderStats(state, deltas)`, `openNationSheet()`, `openLogSheet()`,
  `openProvinceSheet(panel)`, `openDiplomacy()`, `openSpeedSheet()`, `toast(message)`.
  Keep `digits()` and `number()`.
- `web/bridge.js`: unchanged (except the optional `grievances` field if that is added).
- No simulation change is required for anything in this spec.

---

## 11. Open questions for Ziad

1. **The log**: the whole campaign book (every recorded event, capped at 80 lines by `EventProse.Digest`)
   or only the last game day? The render shows the recent end of the book.
2. **The relation number**: keep the province count in the diplomacy row, or add the one-field bridge
   change so the row shows how much the nation resents you (`Grievances`)?
3. **The top bar deltas**: one game day (as specced) or one game month, which is the economy's real cadence
   (`EconomyTicks = 720`)? A month is more honest for treasury, a day is livelier.
