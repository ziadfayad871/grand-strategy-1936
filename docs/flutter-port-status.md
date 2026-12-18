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
| M4 | Screens: province, army, country, war, menu, coach and diplomacy are bespoke; economy and politics still render through the generic sheet | in progress |
| M5 | The five-step coach | done, d2f8467 |
| M6 | Tests to parity: 71 -> 354 | next |
| M7 | Release APK - built and published by main, not here | |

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

## How to run it

```
export PATH=$HOME/flutter/bin:$PATH
cd flutter
flutter test          # 68 tests
flutter analyze lib
```

Flutter 3.50.3 / Dart 3.14.3 at `~/flutter`; Android SDK at `~/android-sdk`; JDK 17 at
`~/jdk/jdk-17.0.21.1+2`. The APK is built on a box with more memory than this one; the
recipe main uses is in `/downloads/flutter-build-recipe.md`.
