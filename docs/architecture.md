# Architecture

## The one rule everything else follows

There is one simulation, in `src/GrandStrategy.Sim`, and both the phone and the server run it. It has no
reference to Unity, no `UnityEngine` type, no `System.Random`, no `DateTime.Now`, and no I/O except the
serializers. That is what makes the headless tests meaningful: they run the exact code the phone runs.

## Layers

```
Unity client (unity/Client)  ── commands ──►  Simulation  ── events ──►  Unity client
ASP.NET host (src/GrandStrategy.Server) ── commands ──►  Simulation  ── events ──►  clients
```

- **Simulation**: world state, tick loop, systems (movement, combat, supply, economy, politics, situations, AI).
- **Commands**: the only way state changes. `SimCommand` is flat and fixed-size; `CommandCodec` writes it to
  bytes. Player taps, AI decisions and server orders all arrive as commands.
- **Event log**: append-only. Every event carries tick, type, actors, province, army, value, the id of the
  decision that caused it, and a visibility scope (public / one nation / one player).
- **Decision log**: one record per AI decision: the chosen action, its score, every factor that built that
  score (raw value, weight applied, points contributed) and every alternative with its score. This is the only
  source for "why did you attack me", the campaign book and the defeat analysis.
- **Persistence**: `SaveCodec` writes the whole world (nations, provinces, armies, treaties, generals, supply
  distances, the full event log and the full decision log) as bytes with a checksum.

## Determinism

- Time is ticks. One tick is one in-game hour. `AdvanceTo(targetTick)` runs exactly that many ticks.
- Randomness is SplitMix64 with one 64-bit state word, stored in the save. No `System.Random` anywhere.
- Iteration is over arrays and lists in insertion order, never over a `Dictionary`.
- Ties in AI scoring are broken by action id then target province id, never by iteration order.
- The same seed plus the same commands produce byte-identical saves: `M1_WorldMapTests.TheSameSeedBuildsTheSameWorld`.

## Public interfaces (what the client and the server may call)

```csharp
ProvinceMap.Load(path)                       // the map, from the committed binary
Simulation.CreateNew(map, seed, config, playerNation)
simulation.Apply(SimCommand)                 // one command, returns CommandResult
simulation.AdvanceTo(tick)                   // advance game time, stops early on an auto-pause
simulation.Save() / Simulation.Load(bytes, map, config)
simulation.World                             // read-only view of state, events, decisions
CatchUpRunner.Run(simulation, targetTick, config)   // chunked catch-up with a report
ExplanationPanel.Explain(world, nation, target, action)  // Arabic text from recorded scores
```

## Hosting reality

The free tier has no background process. The server therefore:

- persists every player order when it arrives,
- checkpoints the world on a schedule and on the last request,
- when any client connects, simulates the elapsed span from the last checkpoint in chunks before serving state.

With nobody connected, no clock runs. There are no push notifications, and the client never claims otherwise.

## What is deliberately not here

- No game logic in UI code: the Unity scripts translate taps into commands and draw what the world says.
- No per-nation scripts: the AI is scoring only.
- No invented data: province geometry, names and capitals come from Natural Earth; the 1936 nation assignment
  is an explicit table in `data/mappings/nations-1936.json` with its limitations written down.

## The Android client

`android/GrandStrategy.Android` is a net8.0-android app that references the same
`GrandStrategy.Sim` library the tests use - the simulation is not forked for the phone.
It reads `data/provinces/world-1936.gsmap` straight from the APK assets, rasterises the
provinces once into a bitmap (pan and zoom move that bitmap, they do not re-tessellate the
outlines), hit-tests a tap with `ProvinceMap.FindProvinceAt`, and drives the clock from the
M3 commands.

Build it with a JDK 17 and the Android SDK (platform 34, build-tools 34.0.0):

```
dotnet workload install android
dotnet build android/GrandStrategy.Android -c Debug \
  -p:AndroidSdkDirectory=$ANDROID_HOME -p:JavaSdkDirectory=$JAVA_HOME
```
