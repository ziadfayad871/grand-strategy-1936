using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using GrandStrategy.Presentation;

/// <summary>
/// Measures what one tick costs the UI thread. On the phone every bridge call runs the simulation and builds the
/// full state JSON synchronously on the WebView thread, so this number is the freeze the player feels.
/// </summary>
internal static class Program
{
    private static int Main(string[] args)
    {
        string mapPath = args.Length > 0 ? args[0] : "data/provinces/world-2026.gsmap";
        string tag = args.Length > 1 ? args[1] : "USA";
        int rounds = args.Length > 2 ? int.Parse(args[2]) : 60;
        if (!File.Exists(mapPath)) { Console.Error.WriteLine("missing map " + mapPath); return 2; }
        // "ai": what the other nations actually do over N days, in numbers. Nothing here is a guess.
        if (args.Length > 3 && args[3] == "ai") return AiReport(mapPath, tag, rounds);

        var bridge = new GameBridge(File.ReadAllBytes(mapPath));
        bridge.Call("boot", "{}");
        bridge.Call("newgame", "{\"tag\":\"" + tag + "\"}");
        bridge.Call("resume", "{}");
        // warm up: the first call builds caches that are not part of a steady-state tick
        bridge.Call("tick", "{\"ticks\":1}");

        // which part of a tick costs the frame: turn the profiler on, run a day, read the breakdown
        Array.Clear(GrandStrategy.Sim.Ai.UtilityBrain.PhaseMs, 0, 4);
        GrandStrategy.Sim.Ai.UtilityBrain.PhaseCalls = 0;
        Array.Clear(GrandStrategy.Sim.Military.SupplySystem.PhaseMs, 0, 5);
        GrandStrategy.Sim.Military.SupplySystem.PhaseCalls = 0;
        bridge.Call("perf", "{\"on\":true}");
        for (int i = 0; i < 24; i++) bridge.Call("tick", "{\"ticks\":1}");
        string perfJson = bridge.Call("perf", "{\"on\":false}");
        Console.WriteLine("per system for one day of ticks: " + perfJson);
        Console.WriteLine("supply phases (fill, nations, interdiction, levels, armies): " +
            "calls " + GrandStrategy.Sim.Military.SupplySystem.PhaseCalls + "  " + string.Join(", ", Array.ConvertAll(GrandStrategy.Sim.Military.SupplySystem.PhaseMs, v => v.ToString("0.000"))));

        var tickMs = new List<double>();
        var stateMs = new List<double>();
        var sizes = new List<int>();
        for (int i = 0; i < rounds; i++)
        {
            var sw = Stopwatch.StartNew();
            string ticked = bridge.Call("tick", "{\"ticks\":1}");
            tickMs.Add(sw.Elapsed.TotalMilliseconds);
            sizes.Add(ticked.Length);

            sw.Restart();
            string state = bridge.Call("state", "{}");
            stateMs.Add(sw.Elapsed.TotalMilliseconds);
            sizes.Add(state.Length);
        }

        Console.WriteLine("ai phases (build, attack, rest) ms: " + string.Join(", ", Array.ConvertAll(GrandStrategy.Sim.Ai.UtilityBrain.PhaseMs, v => v.ToString("0.000"))) + "  calls " + GrandStrategy.Sim.Ai.UtilityBrain.PhaseCalls);
        Console.WriteLine("map " + mapPath + "  nation " + tag + "  rounds " + rounds);
        Report("tick (sim + full state json)", tickMs);
        Report("state only (json build)", stateMs);

        // the other calls the page makes while a player is on the map
        string[] methods = { "save", "provinces", "armies", "selectprovince", "research", "alliancescreen", "score", "diplomacy" };
        foreach (string method in methods)
        {
            var list = new List<double>();
            for (int i = 0; i < 20; i++)
            {
                var sw = Stopwatch.StartNew();
                bridge.Call(method, method == "selectprovince" ? "{\"id\":1}" : "{}");
                list.Add(sw.Elapsed.TotalMilliseconds);
            }
            Report(method, list);
        }
        var day = new List<double>();
        for (int i = 0; i < 20; i++)
        {
            var sw = Stopwatch.StartNew();
            bridge.Call("tick", "{\"ticks\":24}");
            day.Add(sw.Elapsed.TotalMilliseconds);
        }
        Report("tick x24 (one day)", day);
        sizes.Sort();
        Console.WriteLine("payload: median " + (sizes[sizes.Count / 2] / 1024) + " KB, max " + (sizes[sizes.Count - 1] / 1024) + " KB");
        return 0;
    }

    private static void Report(string label, List<double> values)
    {
        var sorted = new List<double>(values);
        sorted.Sort();
        double median = sorted[sorted.Count / 2];
        double p95 = sorted[(int)Math.Min(sorted.Count - 1, Math.Round(sorted.Count * 0.95))];
        Console.WriteLine(label + ": median " + median.ToString("0.0") + " ms, p95 " + p95.ToString("0.0") +
                          " ms, max " + sorted[sorted.Count - 1].ToString("0.0") + " ms");
    }

    /// <summary>
    /// The AI's behaviour as numbers: how many decisions it takes, of what kind, how its armies and money move, and
    /// how much of the map changes hands. Run it before and after a change to say what actually moved.
    /// </summary>
    private static int AiReport(string mapPath, string tag, int days)
    {
        var bridge = new GameBridge(File.ReadAllBytes(mapPath));
        bridge.Call("boot", "{}");
        bridge.Call("newgame", "{\"tag\":\"" + tag + "\"}");
        bridge.Call("resume", "{}");
        var world = bridge.Simulation.World;
        byte player = world.PlayerNation;

        int nations = 0, armiesStart = 0, strengthStart = 0, treasuryStart = 0;
        for (int i = 1; i < world.Nations.Length; i++)
        {
            var nation = world.Nations[i];
            if (nation == null || nation.IsDefeated || nation.Id == player) continue;
            nations++;
            treasuryStart += nation.Treasury;
        }
        for (int a = 0; a < world.Armies.Count; a++)
        {
            if (world.Armies[a].Nation == player) continue;
            armiesStart++;
            strengthStart += world.Armies[a].Strength;
        }
        int decisionsStart = world.Decisions.Count;

        for (int day = 0; day < days; day++)
        {
            world.Paused = false;
            bridge.Call("tick", "{\"ticks\":24}");
        }

        int armiesEnd = 0, strengthEnd = 0, treasuryEnd = 0;
        for (int i = 1; i < world.Nations.Length; i++)
        {
            var nation = world.Nations[i];
            if (nation == null || nation.IsDefeated || nation.Id == player) continue;
            treasuryEnd += nation.Treasury;
        }
        for (int a = 0; a < world.Armies.Count; a++)
        {
            if (world.Armies[a].Nation == player) continue;
            armiesEnd++;
            strengthEnd += world.Armies[a].Strength;
        }

        var counts = new Dictionary<GrandStrategy.Sim.Ai.ActionType, int>();
        var perNation = new Dictionary<byte, int>();
        int attacksOnPlayer = 0, warsOnPlayer = 0;
        for (int i = decisionsStart; i < world.Decisions.Count; i++)
        {
            var record = world.Decisions.All[i];
            if (record.Nation == player) continue;
            counts.TryGetValue(record.Action, out int seen);
            counts[record.Action] = seen + 1;
            perNation.TryGetValue(record.Nation, out int mine);
            perNation[record.Nation] = mine + 1;
            if (record.Action == GrandStrategy.Sim.Ai.ActionType.AttackProvince && record.TargetNation == player) attacksOnPlayer++;
            if (record.Action == GrandStrategy.Sim.Ai.ActionType.AttackProvince && record.TargetNation != 0) warsOnPlayer++;
        }

        Console.WriteLine("AI REPORT · " + days + " days · player " + tag);
        Console.WriteLine("ai nations " + nations + " · decisions " + (world.Decisions.Count - decisionsStart) +
                          " (" + Math.Round((world.Decisions.Count - decisionsStart) / (double)days, 2) + " a day)");
        foreach (var pair in counts)
            Console.WriteLine("  " + pair.Key + " " + pair.Value);
        int active = 0, busiest = 0;
        foreach (var pair in perNation)
        {
            if (pair.Value > 0) active++;
            if (pair.Value > busiest) busiest = pair.Value;
        }
        Console.WriteLine("ai nations that acted " + active + " of " + nations + " · busiest took " + busiest +
                          " decisions in " + days + " days");
        int taken = 0, takenFromPlayer = 0;
        var events = world.Events.Between(Math.Max(0, world.Tick - 24L * days), world.Tick);
        for (int i = 0; i < events.Count; i++)
        {
            if (events[i].Type != GrandStrategy.Sim.Events.EventType.ProvinceOccupied) continue;
            if (events[i].Actor == player) continue;
            taken++;
            if (events[i].Target == player) takenFromPlayer++;
        }
        Console.WriteLine("provinces taken by the ai " + taken + " · of them from the player " + takenFromPlayer);
        Console.WriteLine("armies " + armiesStart + " -> " + armiesEnd + " · strength " + strengthStart + " -> " + strengthEnd);
        Console.WriteLine("treasury " + treasuryStart + " -> " + treasuryEnd);
        Console.WriteLine("attacks on the player " + attacksOnPlayer + " · attacks anywhere " + warsOnPlayer);
        // how far peace is from winning: the best attack score against the peace score, per decision
        double peaceSum = 0, attackSum = 0;
        int peaceSeen = 0, warDecisions = 0;
        for (int i = decisionsStart; i < world.Decisions.Count; i++)
        {
            var record = world.Decisions.All[i];
            if (record.Nation == player) continue;
            double bestAttack = double.NegativeInfinity, peace = double.NegativeInfinity;
            for (int k = 0; k < record.Alternatives.Length; k++)
            {
                var alt = record.Alternatives[k];
                if (alt.Action == GrandStrategy.Sim.Ai.ActionType.AttackProvince && alt.Score > bestAttack) bestAttack = alt.Score;
                if (alt.Action == GrandStrategy.Sim.Ai.ActionType.OfferPeace && alt.Score > peace) peace = alt.Score;
            }
            if (double.IsNegativeInfinity(peace)) continue;
            peaceSeen++;
            peaceSum += peace;
            if (!double.IsNegativeInfinity(bestAttack)) { attackSum += bestAttack; warDecisions++; }
        }
        if (peaceSeen > 0)
            Console.WriteLine("peace scored in " + peaceSeen + " decisions · average peace " +
                              Math.Round(peaceSum / peaceSeen, 2) + " · average best attack " +
                              (warDecisions > 0 ? Math.Round(attackSum / warDecisions, 2).ToString() : "-") +
                              " over " + warDecisions);
        return 0;
    }
}
