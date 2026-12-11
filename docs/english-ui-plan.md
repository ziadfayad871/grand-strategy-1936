# English interface conversion

The client's decision (11 Dec): the interface is English end to end, like the mock-up. Nation and province
names stay as the data has them; numbers use Western digits.

## Where the Arabic lives (counted from the tree at v1.29.1)

| file | Arabic characters | lines |
| --- | --- | --- |
| src/GrandStrategy.Presentation/GameBridge.cs | 1756 | 120 |
| src/GrandStrategy.Sim/World/Organizations.cs | 612 | 23 |
| src/GrandStrategy.Sim/Narrative/ExplanationPanel.cs | 425 | 41 |
| src/GrandStrategy.Sim/Narrative/EventProse.cs | 208 | 19 |
| src/GrandStrategy.Sim/World/Alliances.cs | 133 | 10 |
| src/GrandStrategy.Sim/World/Ministry.cs | 131 | 5 |
| src/GrandStrategy.Sim/World/Nuclear.cs | 130 | 6 |
| src/GrandStrategy.Sim/Narrative/CampaignBook.cs | 129 | 10 |
| src/GrandStrategy.Sim/Narrative/DefeatAnalysis.cs | 124 | 6 |
| src/GrandStrategy.Sim/World/Cheats.cs | 122 | 3 |
| src/GrandStrategy.Sim/Diplomacy/PeaceTerms.cs | 121 | 6 |
| src/GrandStrategy.Sim/World/Government.cs | 110 | 5 |
| web/app.js | 2221 | 158 |
| web/index.html, web/map.js, web/bridge.js | 0 | 0 (done) |

26 C# files in all, 4639 Arabic characters. `web/index.html`, `web/map.js` (chokepoint names) and
`web/bridge.js` (harness messages) are already converted, and `digits()` in `web/app.js` now keeps Western
digits.

## Rules

1. Translate the words, never the data. Nation, province, city, river and sea names come from the map files
   and stay as they are. A test asserts counts, not spellings, so no count moves.
2. Proper names of organisations keep their English names (United Nations, IMF, World Bank, NATO, Warsaw Pact).
3. Keys, ids, command names and CSS classes never change: only the strings a player reads.
4. Fixed tick and determinism are untouched. No `DateTime.Now`, no `System.Random`, no string-dependent logic.
5. After each file, run `dotnet build` and the tests that touch it; after the web files, run
   `tools/audit/start-smoke.py` and `tools/audit/wiring.py`.

## Order

1. `web/app.js` (2221 chars): panel titles, sheet buttons, stat labels, ticker lines, message strings.
2. `GameBridge.cs` (1756): the strings the panels receive, in the same order they are used.
3. `Narrative/*` (EventProse, ExplanationPanel, CampaignBook, DefeatAnalysis): event and reason prose.
4. `World/*` and `Diplomacy/*`: government, ministry, organisation, alliance, nuclear, peace-term labels.
5. Final sweep: a script that fails the build if any Arabic character is left in a player-visible string.
