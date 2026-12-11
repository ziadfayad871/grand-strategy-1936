# Grand Strategy, 1936

A mobile grand-strategy game in the spirit of Age of History and Hearts of Iron IV: real history, real time
with pause, the whole world map, offline first, Arabic first. Three things no competitor does: the AI explains
its decisions, the world catches up while you are away, and a whole campaign plays with no network.

This repository is the build. The design references (four approved screens) are in `docs/design/`.

## What is here

```
src/GrandStrategy.Sim          the simulation library: plain C#, no engine, no Unity, deterministic
src/GrandStrategy.Sim.Tests    xUnit tests that run headless, one file per milestone
tools/GrandStrategy.MapPipeline  converts real Natural Earth provinces into the compact binary map
tools/GrandStrategy.Harness      a console harness that runs a world and prints what happened
tools/preview                    a Python map previewer used to eyeball the committed map data
data/mappings/nations-1936.json  which 1936 nation owns each modern admin-1 unit
data/provinces/world-1936.gsmap  the generated map: 4,576 provinces, 76 nations, 2.0 MB
unity/Client                     the Unity project (opened in Unity; not built here)
docs/                            architecture, balance, the data pipeline, open questions, design
```

## Build and test (no Unity needed)

```
dotnet build src/GrandStrategy.Sim/GrandStrategy.Sim.csproj
dotnet test src/GrandStrategy.Sim.Tests
```

The simulation targets `netstandard2.1` so Unity can consume it unchanged, and it has no reference to any
engine: the tests run it headlessly on a desktop with no graphics at all.

## The map

`data/provinces/world-1936.gsmap` is generated, never hand-edited:

```
dotnet run --project tools/GrandStrategy.MapPipeline -c Release -- \
  --admin1 ne_10m_admin_1_states_provinces.geojson \
  --places ne_10m_populated_places.geojson \
  --mapping data/mappings/nations-1936.json \
  --out data/provinces/world-1936.gsmap \
  --manifest data/provinces/world-1936.manifest.json
```

Both source files come from Natural Earth (public domain). See `docs/data-pipeline.md`.

## Milestones

| | milestone | state |
|---|---|---|
| M1 | world map, ~5,000 real provinces, compact binary, tap to select | done, tested |
| M2 | nations, armies, movement, combat, supply lines | in progress |
| M3 | clock: pause, speed, auto-pause, save anywhere | |
| M4 | utility AI for every nation, decision log persisted | |
| M5 | "why did you attack me", rendered from the recorded scores | |
| M6 | offline catch-up in chunks, with a report | |
| M7 | province memory and permanent reputation | |
| M8 | situational events, defeat analysis, campaign book | |
| M9 | multiplayer: one shared world advanced on demand | |
| M10 | coalitions, spies, proxy war, exhaustion, generals, goals, editor, challenges | |

## Ground rules this code follows

- One simulation, never forked. The device and the server run the same assembly.
- Every state change is a command that serializes to bytes.
- One append-only event log; every system reads from it.
- AI is utility scoring with four weights, never if/else scripts, and every decision is recorded.
- The clock advances by in-game time, never by wall clock.
- No network for single player.
- No LLM in nation decisions.
- No promise the free hosting cannot keep: the world catches up when someone connects, and there are no
  background notifications.
