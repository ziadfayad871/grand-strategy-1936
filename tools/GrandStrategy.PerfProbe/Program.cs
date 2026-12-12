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
}
