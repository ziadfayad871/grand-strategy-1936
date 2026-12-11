using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using GrandStrategy.Presentation;
using GrandStrategy.Sim.Map;

/// <summary>
/// Writes the payloads the browser harness replays: real responses from the real simulation, so a screenshot of
/// the page in a headless browser shows the same numbers the phone would show. Never hand-written JSON.
/// </summary>
internal static class Program
{
    private static int Main(string[] args)
    {
        if (args.Length < 3)
        {
            Console.Error.WriteLine("usage: FixtureDump <map.gsmap> <outDir> <playerTag>");
            return 2;
        }
        string mapPath = args[0];
        string outDir = args[1];
        string playerTag = args[2];
        Directory.CreateDirectory(outDir);

        byte[] mapBytes = File.ReadAllBytes(mapPath);
        GameBridge bridge = new GameBridge(mapBytes);

        File.WriteAllText(Path.Combine(outDir, "map.b64"), Convert.ToBase64String(mapBytes));
        Save(outDir, "boot", bridge.Call("boot", "{}"));
        Save(outDir, "newgame", bridge.Call("newgame", "{\"tag\":\"" + playerTag + "\"}"));
        bridge.Call("resume", "{}");

        for (int i = 0; i < 120; i++)
        {
            string ticked = bridge.Call("tick", "{\"ticks\":24}");
            if (i % 20 == 0) Console.WriteLine("ticked to " + ExtractDate(ticked) + "  wars on player: " + WarsOnPlayer(bridge));
        }

        ProvinceMap map = bridge.Map;
        int playerNation = -1;
        for (int i = 0; i < map.Nations.Length; i++)
        {
            if (string.Equals(map.Nations[i].Tag, playerTag, StringComparison.OrdinalIgnoreCase)) playerNation = map.Nations[i].Id;
        }

        int own = -1, other = -1, third = -1;
        var world = bridge.Simulation.World;
        for (int i = 0; i < world.Provinces.Length && (own < 0 || other < 0 || third < 0); i++)
        {
            byte owner = world.Provinces[i].Owner;
            if (owner == playerNation && own < 0) own = i;
            else if (owner != playerNation && other < 0) other = i;
            else if (owner != playerNation && other >= 0 && owner != world.Provinces[other].Owner && third < 0) third = i;
        }

        int richest = -1;
        for (int i = 0; i < world.Provinces.Length; i++)
        {
            if (world.Provinces[i].Memory.Count > (richest < 0 ? 0 : world.Provinces[richest].Memory.Count)) richest = i;
        }

        Save(outDir, "state", bridge.Call("state", "{}"));
        if (own >= 0) Save(outDir, "province-own", bridge.Call("selectprovince", "{\"id\":" + own + "}"));
        if (other >= 0) Save(outDir, "province-other", bridge.Call("selectprovince", "{\"id\":" + other + "}"));
        if (third >= 0) Save(outDir, "province-third", bridge.Call("selectprovince", "{\"id\":" + third + "}"));

        // If nothing has been decided against the player yet, put the player in a real war so the why panel
        // has a recorded decision to explain rather than a placeholder.
        string why = bridge.Call("why", "{}");
        if (why.Contains("\"empty\":true") && args.Length >= 4)
        {
            Console.WriteLine("declaring war on " + args[3]);
            bridge.Call("war", "{\"tag\":\"" + args[3] + "\"}");
            for (int i = 0; i < 40 && why.Contains("\"empty\":true"); i++)
            {
                bridge.Call("tick", "{\"ticks\":24}");
                why = bridge.Call("why", "{}");
            }
        }
        for (int i = 0; i < 12 && why.Contains("\"empty\":true"); i++)
        {
            bridge.Call("tick", "{\"ticks\":24}");
            why = bridge.Call("why", "{}");
        }
        Save(outDir, "why", why);
        if (richest >= 0) Save(outDir, "memory", bridge.Call("memory", "{\"province\":" + richest + "}"));
        if (richest >= 0) Save(outDir, "province-memory", bridge.Call("selectprovince", "{\"id\":" + richest + "}"));
        // The catch-up report is the offline one: run it over the days right after the war so it has real items.
        Save(outDir, "catchup", bridge.Call("catchup", "{\"hours\":72}"));
        Save(outDir, "state-after-catchup", bridge.Call("state", "{}"));
        Save(outDir, "book", bridge.Call("book", "{}"));
        Save(outDir, "score", bridge.Call("score", "{}"));
        Save(outDir, "state-later", bridge.Call("state", "{}"));

        Console.WriteLine("wrote fixtures to " + outDir + " (era " + bridge.Era + ")");
        return 0;
    }

    private static string WarsOnPlayer(GameBridge bridge)
    {
        var world = bridge.Simulation.World;
        var player = world.Nation(world.PlayerNation);
        return player == null ? "?" : player.AtWarWith.Count.ToString();
    }

    private static string ExtractDate(string json)
    {
        using (JsonDocument document = JsonDocument.Parse(json))
        {
            JsonElement state;
            if (document.RootElement.TryGetProperty("state", out state) && state.TryGetProperty("date", out JsonElement date))
                return date.GetString();
        }
        return "?";
    }

    private static void Save(string dir, string name, string json)
    {
        File.WriteAllText(Path.Combine(dir, name + ".json"), json);
        Console.WriteLine("  " + name + ".json  " + json.Length + " bytes");
    }
}
