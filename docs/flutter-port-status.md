# Flutter port: status

Branch `flutter-port`. The C# tree and the web UI on `main` are the reference and stay
untouched; this branch carries the port. Everything here is measured, not estimated:
`flutter test` and `flutter analyze` run in the repo.

## Where the port stood when we took it

- `flutter/lib` 14,211 Dart lines: 12,172 of simulation, 1,554 of map, 106 of UI (`main.dart`).
- 8 test files, 54 test cases, and it did not compile: `decision_cards.dart` imported
  `dart:max`, `simulation.dart` used C# `for (x : list)` syntax, and the last commit
  emitted two event types that did not exist.

## Milestones

| # | What | State |
|---|------|-------|
| M0 | Make it compile; suite runs | done, dd8577b |
| M1 | Bridge: state, clock, save/load, province card, every command verb | done, 3db0699 |
| M2a | Country card, army card, move preview, recruit quote | done, f5701cf |
| M2b | War screen and peace terms (term codes fixed) | done, da4da57 |
| M2c | Factions and covert war | done, 6cec4fe |
| M2d | Diplomacy sheet | done, efab9b8 |
| M2e | Water, resources, bank, press, politics | done, 6e6dc0d |
| M2f | Infrastructure, industry, characters | done, 38273a6 |
| M2g | Society, editor, customs | done, 7b37400 |
| M3 | App runs: start, country pick, map screen, four cards | done, fed31af |
| M3b | Cairo font bundled and pinned | done, d2607b8 |
| M3c | Supply in Arabic words, unbuilt province shows a dash | done, 08837b4 |
| M2h..M2q | Every remaining panel: unrest, research, bases, debts, organizations, focus, coalition, why, timeline, log, air, fleets, card, alliances, missiles, people memory, book, score, memory | done |
| M6a | CatchUpRunner ported - the away report is real | done, c59c4ec |
| M4d | The diplomacy screen gets its own layout | done, 2c703f4 |
| M4a | Menu and the generic panel sheet, so every panel is reachable | done, a9eb4ba |
| M4b | Arabic flags, translated column headers above their columns | done, e112836 |
| M4c | Panels hug their content instead of the window | done, d478fc9 |
| M4d | The diplomacy screen gets its own layout | done, 2c703f4 |
| M4e | Economy, politics and campaign-record screens with their own layouts | done, this commit |
| M4 | Screens: every one of them bespoke - province, army, country, war, menu, coach, diplomacy, economy, politics, record | done |
| M4f | One sheet frame: content-sized, capped at the space it is given, scrolls with a visible bar. Top and bottom bars fit a phone. Coach never covers a sheet | done |
| M5 | The five-step coach | done, d2f8467 |
| M6 | Tests to parity, with the C# suite as the specification: 353 gameplay cases ported; one profiling case intentionally excluded | 438 Dart tests pass across 90 files |
| M7 | Release APK - built and published by main, not here | |

## Which C# cases are ported

The C# suite has 354 `[Fact]` cases. The Dart suite carries 353 named counterparts.
`ProfilingHasASlotForFactions` is deliberately excluded because the Flutter port does not ship
the profiler. The full Dart run passed: 438 tests across 90 files in four batches (128 + 107 + 113 + 90).

| C# file | Cases | Ported |
|---|---|---|
| M1_WorldMapTests | 14 | yes |
| M2_ArmySupplyCombatTests | 6 | yes |
| M3_ClockAndSaveTests | 5 | yes |
| M4_UtilityAiTests | 4 | yes |
| M5_ExplanationTests | 3 | yes |
| M6_DiplomacyEspionageTests | 6 | yes |
| M7_ScenarioChallengeTests | 4 | yes |
| M8_CatchUpTests | 3 | yes |
| M9_SharedWorldTests | 3 | yes |
| M10_NarrativeTests | 2 | yes |
| M11_ModernEraTests | 5 | yes |
| M12_AiWarTests | 2 | yes |
| M12_ProvinceNameTests | 2 | yes |
| M13_NarrativeTests | 4 | yes |
| M14_ClaimsAndTruceTests | 11 | yes |
| M14_GroundCostsTests | 1 | yes |
| M15_AllianceAndBlockadeTests | 4 | yes |
| M15_EconomyTests | 4 | yes |
| M16_ChokepointsTests | 3 | yes |
| M16_FocusTests | 4 | yes |
| M17_GovernmentTests | 5 | yes |
| M18_BuildCatalogueTests | 4 | yes |
| M19_MinistryTests | 5 | yes |
| M20_SubjectTests | 6 | yes |
| M21_BatchBuildTests | 6 | yes |
| M22_ReligionTests | 6 | yes |
| M23_NuclearTests | 6 | yes |
| M24_ArmamentTests | 6 | yes |
| M25_SubjugationTests | 7 | yes |
| M26_AiPlaysTests | 5 | yes |
| M27_DemandDeadlineTests | 5 | yes |
| M28_GeneralLoyaltyTests | 4 | yes |
| M28_SubjectListTests | 5 | yes |
| M29_ElectionTests | 3 | yes |
| M29_PeaceTermsTests | 7 | yes |
| M30_CheatTests | 7 | yes |
| M30_MissileTests | 3 | yes |
| M31_AllianceTests | 5 | yes |
| M31_TradeTests | 3 | yes |
| M32_AllianceScreenTests | 5 | yes |
| M32_CourtTests | 3 | yes |
| M32_DifficultyTests | 5 | yes |
| M33_OrganizationTests | 5 | yes |
| M33_RecruitOrderTests | 5 | yes |
| M33_UnrestTests | 3 | yes |
| M34_ArabicExplanationTests | 2 | yes |
| M34_DebtTests | 5 | yes |
| M35_DemographyTests | 5 | yes |
| M35_RelationTests | 3 | yes |
| M36_BaseTests | 9 | yes |
| M36_CountryActionTests | 4 | yes |
| M37_NavyTests | 6 | yes |
| M37_ResearchTreeTests | 8 | yes |
| M38_AirTests | 5 | yes |
| M38_EmbassyTests | 6 | yes |
| M38_FuelTests | 8 | yes |
| M39_ResearchTests | 5 | yes |
| M39_SupplyEffectTests | 2 | yes |
| M40_MarchingPositionTests | 2 | yes |
| M40_PressTests | 5 | yes |
| M41_CentralBankTests | 5 | yes |
| M41_StanceAndRoadsTests | 3 | yes |
| M42_FactionsAndHybridWarTests | 6 | 5 of 6; profiling excluded |
| M42_ResourcesTests | 7 | yes |
| M43_WaterTests | 4 | yes |
| M44_CustomsTests | 4 | yes |
| M45_FrontAndTimelineTests | 2 | yes |
| M45_WorldEditorTests | 5 | yes |
| M46_PolicyAndMarchTests | 2 | yes |
| M46_SocietyTests | 5 | yes |
| M47_BetrayalTests | 6 | yes |
| M48_IndustryTests | 5 | yes |
| M49_InfrastructureTests | 3 | yes |
| M50_DecisionCardTests | 5 | yes |
| M51_PeopleMemoryTests | 3 | yes |

## The map, and what it is aiming at

The reference is Age of Civilizations, the first one: flat solid fills with no shading,
thick borders between countries and thin ones inside them, one plain sea, big country
names and small province names, and very little chrome. Not Age of History 3 - no
layers, no texture, no gloss.

- **Pinch zoom tracks the fingers.** `details.scale` is measured from the start of the
  gesture, so multiplying the running scale by it compounds and the zoom accelerates
  away from the hand. The canvas keeps the scale the gesture began at and the map point
  that was under the fingers, and solves for the offset each update.
- **Country names are spread across the country.** The name is laid out once at 100 px
  and scaled so it fills most of the box the country's own provinces occupy, with the
  height held to a 7-22 logical pixel band on screen so a short name in a wide country
  does not blow up. Country names fade out between 1.1x and 2.1x; province names fade in
  between 2.2x and 3.0x at 11 logical pixels tall.
- **A tap picks a country below 1.6x and a province above it.** At world zoom the
  provinces are not what a finger is aiming at.
- **Borders are split by an ownership raster, not by path unions.** Unioning each
  nation's provinces into one outline took 31.6 s for the map; instead the map's boundary
  segments are classified once per ownership change by sampling a 512x256 ownership
  raster on both sides of each segment. Inside a country the segments go to the thin
  path, between countries and on the coast to the heavy one: two draw calls for the whole
  map. The split costs 344 ms once, and a frame is 41 ms of paint at world zoom, 21 ms at
  2.6x, 15 ms at 9x in the test host.
- **Numbers stay in Latin digits, and the case that said otherwise was wrong.**
  M10_NarrativeTests asserted the campaign book writes the year in Arabic-Indic digits,
  but C# `ArabicText.Digits` returns Latin digits and `IndicDigits` is declared and never
  used: that case was asserting behaviour its own implementation has never had. Main's
  call is to keep Latin digits everywhere, as the top bar already does, so the C#
  expectation was corrected to 1936 rather than every number in the interface changed.

## The screens, and what they are aiming at

Same reference as the map: Age of Civilizations. Very little chrome, one compact box
per thing you select, and the map is the screen.

- **The province box is one small box, 258 wide.** The name, one line of figures with
  icons instead of labelled rows (owner flag, people, supply, unrest, and the occupier
  when it is occupied), the religion line the WebView card carries as one dim line, the
  armies standing there as chips, and three buttons: recruit, build, country. The
  labelled rows live in the panels, not on the map.
- **The country box is the same shape, 268 wide.** Name, relation, provinces, army,
  treasury on one line, what they last said, and the moves as chips that carry their
  cost, with the reason printed on a chip that cannot be pressed.
- **The army box is the same shape.** Its own lines are tight, its actions are chips.
- **The strip under the map keeps only what the province box does not**: the army's
  move, the war and the next month. Recruit, build and country were duplicated there
  and are gone; `app_test.dart` asserts the strip does not repeat the box, and the
  province card test asserts the box carries all three.
- **The bars are a step thinner**: the top bar 42 high (from 52), the bottom 44 (from
  56), so the map gets the room back. The coach card is 300 wide (from 360) with one
  step smaller type, and it still stays off the cards it points at.

## Speed on a weak phone

The map used to fill every visible province, draw both boundary layers and lay out
every name on every frame. On a 4,558-province world that is the same work whether
the finger is moving or not.

Now, once the map is zoomed in far enough for province names to appear, the whole
still layer (fills, borders and names) is drawn into one image covering the window
plus a 35% margin at the device's own pixel density, and a frame draws that image
and nothing else. It is redrawn when the zoom moves more than 6%, when the window
walks off the recorded ground, or when ownership changes. Below that zoom the vector
pass is cheaper than an image and stays.

Measured on a desktop AOT/JIT build, recording a frame of the map (not rasterising
it): fills plus borders alone were 0.02–0.2 ms, and the names were 2.2–7.9 ms of a
frame. A cached frame is 0.02–1.3 ms; redrawing the image costs 17–27 ms and happens
only on a zoom bucket change or a long pan. Those are not phone numbers: the frame
counter in the app is what counts.

### Where a month of game time goes

`flutter/tool/benchmark_month.dart` runs the same month with one system switched
off at a time on the 4,558-province 2026 world (desktop AOT, best of three):

| month | ms |
| --- | --- |
| as it stands | 343 |
| without AI decisions | 109 |
| without supply recalculation | 286 |
| without situation checks | 339 |
| without the monthly economy | 324 |
| without AI and economy | 89 |

The AI pass is about two thirds of a turn. That is the next thing to cut, and it
has to be measured on the phone, not here.

The counter: tap `v1.0.0` on the start screen and the map shows the average and the
worst frame in milliseconds, from the last 120 frames.

## The month report and country moves

A manual turn answers with the lines the player saw during it: battles, ground taken
or lost, a building finished, at most six, from the same digest the campaign record
uses. The map shows the first three over it with a close link.

Country moves were already pressable; the card now rebuilds from the world after one
lands, so the relation, the costs and the greyed-out reasons are the ones that apply
now instead of the ones it opened with.

## The province economy line

The province card carries one line: monthly goods, the one-off factory price, and
the goods per month that factory adds. It is not a profit figure. Production is
computed by `ProductionSystem.goodsOutput`, the same helper the monthly step uses,
so the numbers include the province's wealth, its current building, and the coal
multiplier; general tax, upkeep, trade and difficulty stay in the economy screen.
A test builds the factory through the bridge, runs a real production month on both
worlds and checks the quoted gain against the difference in `province.goods`.

## Manual month turns

The Month button now advances 720 game ticks (30 days) in one turn. The legacy
live-clock command still caps work at 240 ticks and can stop for auto-pause events.
Manual turns finish the requested month, preserve the play/pause setting, and keep
all events in the log. The old snapshot stays on screen until the result is ready.

On the 4,558-province 2026 map with Egypt, six desktop AOT samples measured a full
month at roughly 0.99–1.03 s before the combat indexing change and 0.63–0.69 s after
it. The new background turn returned control in 10–14 ms and finished in 0.69–0.74 s.
This is desktop timing, not a phone measurement. The save hash for the synchronous
benchmark was identical before and after the combat change. Re-run with
`dart compile exe tool/benchmark_turn.dart` from `flutter/`.

## Decisions taken where the spec was silent

1. **The bridge is one class with the same verbs and payload keys as `GameBridge.cs`.**
   A screen that worked against the WebView bridge asks the same question here and
   reads the same field names, so a payload difference is a porting bug, not a design
   choice.
2. **Unported verbs answer `{"ok": false, "message": "not ported yet: <verb>"}`.** A
   silent empty payload would look like a real answer; this cannot be mistaken for one.
   `test/bridge_test.dart` pins that behaviour - when a verb is ported, that test's
   target moves to the next unported one.
3. **The C# `CommandType` values are the port's values.** Dart's `CommandOutcome` has
   fewer names than C#'s, so the refusal sentences are mapped onto the ones that exist.
4. **Trade routes** (Ziad's last commit) have no C# counterpart and no event ids; the
   two ids were added (`95`, `96`) so the feature compiles. Main's call: keep the
   feature, keep it isolated, and count parity on C# behaviour only.
5. **Profiling is deliberately out.** `Simulation.Profiling` was not ported: it is a
   developer diagnostic, nothing in the game reads it, and the `perf` verb answers that
   it is not ported rather than reporting zeros that look like a measurement.
6. **The bridge is complete.** All 139 verbs in `GameBridge.cs` have a Dart
   implementation with the same payload keys.
7. **Arabic where the WebView card is Arabic.** Supply words, equipment, formation
   type and the province card's dashes follow `GameBridge.cs` exactly rather than being
   re-worded.
8. **A group screen fetches its panels once.** Economy, politics and the record each
   ask the bridge for all their verbs in one go when the screen opens, so the figures on
   screen are one snapshot of the world rather than several moments. The verbs and their
   payload keys are the C# ones; only the layout is the screen's.
9. **The score panel's row labels are translated in the screen.** `Score()` in
   `GameBridge.cs` labels its rows in English ("Provinces", "Treasury", "Wars declared");
   an Arabic-first screen would show seven English words. The seven known labels are
   said in Arabic by the screen and any label it does not know passes through untouched.
10. **The campaign book's scaffolding is translated in the screen.** `CampaignBook.Build`
    emits four fixed English lines around Arabic prose and Arabic dates. The four shapes
    are re-said in Arabic (`كتاب الحملة:`, `من … إلى …`, the tally line, and the empty
    period sentence); the bullet lines, the dates and the turning point pass through
    verbatim, and the English build of the book is unchanged for anyone reading the C#.
11. **Blank figures read as a dash.** A field the engine left empty (the next election
    for a monarchy, for one) shows `—`, never an empty line.
12. **One frame for every sheet over the map.** `SheetFrame` gives a sheet its widest
    allowed width, caps its height at the space it was given, and scrolls inside that
    with a visible bar. A sheet is sized to its content, never stretched to the window,
    and nothing runs off the bottom of a phone in landscape. The tests run at 800x360,
    which is what a handset actually gives.
13. **The coach keeps out of the way.** It sits in the bottom corner opposite the cards
    it points at (province, army, country) and never covers them; it does not appear at
    all over a sheet the player opened to browse (menu, economy, politics, record,
    diplomacy, war), because none of the five steps asks for those.
14. **The top and bottom bars compress on a narrow screen.** Under 900 points the
    figures scroll sideways, the speed chips tighten, next-day and the war button
    become icons, and the order buttons scroll. Nothing is hidden from the player and
    nothing overflows.

## How to run it

```
export PATH=$HOME/flutter/bin:$PATH
cd flutter
flutter test          # split into batches if the runner has a time limit
flutter analyze lib
```

Flutter 3.50.3 / Dart 3.14.3 at `~/flutter`; Android SDK at `~/android-sdk`; JDK 17 at
`~/jdk/jdk-17.0.21.1+2`. The APK is built on a box with more memory than this one; the
recipe main uses is in `/downloads/flutter-build-recipe.md`.

## Province tap flow (in progress)

Target, from his walkthrough of the reference:

- Own province: yellow outline, country panel on the left (name, CORES, population, income), resource row along the top.
- Foreign province: bottom action bar MOVE / RECRUIT / MORE / MOVE TO / GENOCIDE, with the owner-and-cores banner under it.
- MORE: scrolling panel with Buildings (build all, fortress, watchtower, workshop, nuclear reactor, shelter, library, armoury, supply camp, each with cost and effect), Decrees (festival, assimilate, invest x2), Army (conscript, disband, plunder), Province (abandon). Bar stays visible while the panel is open.
- RECRUIT: province name, conscript row with troops, cost and a recruit-and-move box; the unit appears on the map with its number; progress bar and turns remaining, NEXT TURN / DISBAND.
- MOVE TO: pick the destination, order card reads "Move <n> units (<n>)" with turns, the unit walks and stops beside the target, the target gets the yellow outline.

The simulation today has recruitArmy (instant), moveArmy, disbandArmy, buildBuilding, batchBuild, buildFortification, plus province selection and the country panel.

Missing before those panels can be honest:

1. Cores: a per-nation claimed-province set, saved with the world, counted in the country panel and shown in the province banner.
2. Decrees as commands: festival, assimilate, invest (two kinds), plunder, genocide.
3. Multi-turn recruitment: a queue on the province with a target size and turns remaining, ticked monthly, the army growing on the map, disband cancelling it.
4. Recruit-and-move: the queued unit marches by itself once it reaches full strength.

Then the UI: bottom action bar, scrolling orders panel, recruit panel with progress, move-to order card. Each panel gets a golden at 800x360 and a test on the command it issues.
