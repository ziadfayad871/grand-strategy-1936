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
| M0 | Make it compile; suite runs | done, 54 tests |
| M1 | Bridge: state payload, clock, save/load, province card, and every command verb | done: 102 of 139 verbs, 6 bridge tests |
| M2 | Bridge: the panel verbs (39 left) | next |
| M3 | Screens: start, country pick, map HUD, province card, order bar | |
| M4 | Screens: war, diplomacy, economy, politics, save/load, settings | |
| M5 | The five-step coach | |
| M6 | Tests to parity: 54 -> 354 | |
| M7 | Signed APK | |

## Decisions taken where the spec was silent

1. **The bridge is one class with the same verbs and payload keys as `GameBridge.cs`.**
   A screen that worked against the WebView bridge asks the same question here and
   reads the same field names, so a payload difference is a porting bug, not a design
   choice.
2. **Unported verbs answer `{"ok": false, "message": "not ported yet: <verb>"}`.** A
   silent empty payload would look like a real answer; this cannot be mistaken for one.
   `test/bridge_test.dart` pins that behaviour.
3. **The C# `CommandType` values are the port's values.** Dart's `CommandOutcome` has
   fewer names than C#'s, so the refusal sentences are mapped onto the ones that exist
   rather than inventing new outcome codes.
4. **Trade routes** (his last commit) have no C# counterpart and no event ids; the two
   ids were added (`95`, `96`) so the feature compiles. Flagged, not removed.

## How to run it

```
export PATH=$HOME/flutter/bin:$PATH
cd flutter
flutter test
flutter analyze
flutter build apk --release
```

Flutter 3.50.3 / Dart 3.14.3, installed in the sandbox at `~/flutter`.
