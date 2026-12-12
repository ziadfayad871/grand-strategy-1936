using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using GrandStrategy.Presentation;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

/// <summary>
/// Writes the payloads the browser harness replays: real responses from the real simulation, so a screenshot of
/// the page in a headless browser shows the same numbers the phone would show. Never hand-written JSON.
/// </summary>
internal static class Program
{
    private static int Main(string[] args)
    {
        if (args.Length == 2 && args[0] == "bridge-test")
        {
            var bridgeTest = new GameBridge(File.ReadAllBytes(args[1]));
            string line;
            while ((line = Console.ReadLine()) != null)
            {
                try
                {
                    using JsonDocument input = JsonDocument.Parse(line);
                    Console.WriteLine(bridgeTest.Call(input.RootElement[0].GetString(), input.RootElement[1].GetRawText()));
                }
                catch (Exception e) { Console.WriteLine(JsonSerializer.Serialize(new { ok = false, error = e.Message })); }
            }
            return 0;
        }
        if (args.Length >= 2 && args[0] == "diag") return Diag.Run(args[1]);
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
        {
            var w = bridge.Simulation.World;
            int moving = 0, changed = 0, wars = 0;
            for (int i = 0; i < w.Armies.Count; i++) if (w.Armies[i].MoveTarget >= 0) moving++;
            for (int i = 0; i < w.Provinces.Length; i++) if (w.Provinces[i].Owner != map.Provinces[i].NationId) changed++;
            for (int i = 0; i < w.Nations.Length; i++) wars += w.Nations[i].AtWarWith.Count;
            Console.WriteLine("after " + (w.Tick / 24) + " days: armies " + w.Armies.Count + ", moving " + moving +
                              ", provinces that changed hands " + changed + ", war declarations " + (wars / 2));
        }
        {
            var w = bridge.Simulation.World;
            for (int n = 1; n < w.Nations.Length; n++)
            {
                NationState nation = w.Nations[n];
                if (nation.AtWarWith.Count == 0) continue;
                Army strongest = null;
                for (int i = 0; i < w.Armies.Count; i++)
                {
                    Army army = w.Armies[i];
                    if (army.Nation != nation.Id) continue;
                    if (strongest == null || army.Strength > strongest.Strength) strongest = army;
                }
                if (strongest == null) continue;
                byte enemy = nation.AtWarWith[0];
                int enemyProvince = -1;
                for (int i = 0; i < w.Provinces.Length && enemyProvince < 0; i++)
                    if (w.Provinces[i].Owner == enemy) enemyProvince = i;
                if (enemyProvince < 0) continue;
                int hop = GrandStrategy.Sim.Military.MovementSystem.NextHopToward(bridge.Simulation, nation.Id, strongest.ProvinceId, enemyProvince, 600);
                int[] near = map.Neighbors(strongest.ProvinceId);
                Console.WriteLine("AI " + nation.Tag + " at war with " + w.Nations[enemy].Tag + ": army " + strongest.Id +
                                  " in " + strongest.ProvinceId + " (neighbours " + near.Length + "), enemy province " + enemyProvince +
                                  ", next hop " + hop);
                break;
            }
        }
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
        Save(outDir, "diplomacy", bridge.Call("diplomacy", "{}"));
        Save(outDir, "alliancescreen", bridge.Call("alliancescreen", "{}"));
        Save(outDir, "organizations", bridge.Call("organizations", "{}"));
        Save(outDir, "debts", bridge.Call("debts", "{}"));
        Save(outDir, "bases", bridge.Call("bases", "{\"province\":" + own + "}"));
        Save(outDir, "air", bridge.Call("air", "{\"province\":" + own + "}"));
        Save(outDir, "research", bridge.Call("research", "{}"));
        Save(outDir, "armies", bridge.Call("armies", "{}"));
        Save(outDir, "provinces", bridge.Call("provinces", "{}"));
        Save(outDir, "fleets", bridge.Call("fleets", "{\"province\":" + own + "}"));
        if (own >= 0) Save(outDir, "province-own", bridge.Call("selectprovince", "{\"id\":" + own + "}"));
        if (other >= 0) Save(outDir, "province-other", bridge.Call("selectprovince", "{\"id\":" + other + "}"));
        if (third >= 0) Save(outDir, "province-third", bridge.Call("selectprovince", "{\"id\":" + third + "}"));
        // the country card a foreign province opens, dumped from the engine with its own relation and prices
        if (other >= 0)
        {
            GrandStrategy.Sim.World.NationState owner = world.Nation(world.Province(other).Owner);
            if (owner != null && owner.Tag != playerTag)
                Save(outDir, "country", bridge.Call("countrypanel", "{\"tag\":\"" + owner.Tag + "\"}"));
        }

        // A province panel with a live multi-selection, dumped from the engine so the batch order is drawn from
        // its own numbers rather than from anything the harness made up.
        int second = -1;
        for (int i = 0; i < world.Provinces.Length && second < 0; i++)
            if (i != own && world.Provinces[i].Controller == playerNation) second = i;
        if (own >= 0 && second >= 0)
        {
            bridge.Call("selecttoggle", "{\"province\":" + own + "}");
            bridge.Call("selecttoggle", "{\"province\":" + second + "}");
            Save(outDir, "province-batch", bridge.Call("selectprovince", "{\"id\":" + own + "}"));
            bridge.Call("clearselection", "{}");
        }

        // A world started with the console enabled
        world.CheatsEnabled = true;
        Save(outDir, "state-cheats", bridge.Call("state", "{}"));
        world.CheatsEnabled = false;

        // A state where a machine nation is offering the player peace
        byte peaceFrom = 0;
        for (int i = 1; i < world.Nations.Length && peaceFrom == 0; i++)
            if (i != playerNation && !world.Nations[i].IsDefeated) peaceFrom = (byte)i;
        if (peaceFrom != 0)
        {
            world.Nation((byte)playerNation).PendingPeaceFrom = peaceFrom;
            world.Nation((byte)playerNation).PeaceExpiresTick = world.Tick + GrandStrategy.Sim.Diplomacy.PeaceTerms.OfferWindowTicks;
            Save(outDir, "state-peace", bridge.Call("state", "{}"));
            world.Nation((byte)playerNation).PendingPeaceFrom = GrandStrategy.Sim.World.Subjects.NoOverlord;
            world.Nation((byte)playerNation).PeaceExpiresTick = 0;
        }

        // A diplomacy sheet with a real subject of the player's in it
        byte vassal = 0;
        for (int i = 1; i < world.Nations.Length && vassal == 0; i++)
            if (i != playerNation && !world.Nations[i].IsDefeated) vassal = (byte)i;
        if (vassal != 0)
        {
            world.Nation(vassal).Subject = GrandStrategy.Sim.World.SubjectKind.Vassal;
            world.Nation(vassal).Overlord = (byte)playerNation;
            Save(outDir, "diplomacy-vassal", bridge.Call("diplomacy", "{}"));
            world.Nation(vassal).Subject = GrandStrategy.Sim.World.SubjectKind.Independent;
            world.Nation(vassal).Overlord = GrandStrategy.Sim.World.Subjects.NoOverlord;
        }

        // A state where a machine nation is waiting for the player's answer to a demand for submission
        byte demander = 0;
        int demanderSize = -1;
        for (int i = 1; i < world.Nations.Length; i++)
        {
            if (i == playerNation || world.Nations[i].IsDefeated) continue;
            int size = world.CountControlledBy((byte)i);
            if (size > demanderSize) { demanderSize = size; demander = (byte)i; }
        }
        if (demander != 0)
        {
            world.Nation((byte)playerNation).PendingDemandFrom = demander;
            world.Nation((byte)playerNation).DemandExpiresTick = world.Tick + GrandStrategy.Sim.Diplomacy.Subjugation.DemandWindowTicks;
            Save(outDir, "state-demanded", bridge.Call("state", "{}"));
            world.Nation((byte)playerNation).PendingDemandFrom = GrandStrategy.Sim.World.Subjects.NoOverlord;
            world.Nation((byte)playerNation).DemandExpiresTick = 0;
        }

        // A state with a real multi-selection, so the picked provinces can be drawn on the map
        int selA = -1, selB = -1;
        for (int i = 0; i < world.Provinces.Length; i++)
        {
            if (world.Provinces[i].Controller != playerNation) continue;
            if (selA < 0) selA = i;
            selB = i;   // the last one held, so the two picked provinces are far apart and both are visible
        }
        if (selA >= 0 && selB >= 0)
        {
            bridge.Call("selecttoggle", "{\"province\":" + selA + "}");
            bridge.Call("selecttoggle", "{\"province\":" + selB + "}");
            Save(outDir, "state-selected", bridge.Call("state", "{}"));
            bridge.Call("clearselection", "{}");
        }

        // A state with armour and aircraft bought through the real commands, so the map badge and the army drawer
        // can be rendered with equipment on them. The numbers come from the engine, not from the harness.
        Army armed = null;
        for (int i = 0; i < world.Armies.Count && armed == null; i++)
            if (world.Armies[i].Nation == playerNation) armed = world.Armies[i];
        if (armed != null)
        {
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                if (world.Provinces[i].Controller != playerNation) continue;
                world.Provinces[i].Building = (byte)GrandStrategy.Sim.Economy.BuildingKind.MilitaryIndustry;
                world.Provinces[i].BuildProgress = 100;
                break;
            }
            for (int i = 0; i < 6; i++) bridge.Call("tanks", "{\"army\":" + armed.Id + "}");
            for (int i = 0; i < 3; i++) bridge.Call("planes", "{\"army\":" + armed.Id + "}");
            // a real base on our own ground, built by the engine, so the map render has one to draw
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                if (world.Provinces[i].Owner != playerNation || world.Provinces[i].IsCapital) continue;
                if (GrandStrategy.Sim.World.BaseSystem.At(world, i) != null) continue;
                world.Nation((byte)playerNation).Treasury += GrandStrategy.Sim.World.BaseSystem.BuildCost;
                string built = bridge.Call("buildbase", "{\"province\":" + i + ",\"kind\":1}");
                Console.WriteLine("base staged: province " + i + " -> " + built.Substring(0, Math.Min(90, built.Length)));
                break;
            }
            // a naval base on our own coast: its range is a real walk over sea lanes, which is the number the
            // province card has to show, so the render needs one that actually reaches somewhere
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                if (world.Provinces[i].Owner != playerNation || world.Provinces[i].IsCapital) continue;
                if (!map.Provinces[i].IsCoastal) continue;
                if (GrandStrategy.Sim.World.BaseSystem.At(world, i) != null) continue;
                world.Nation((byte)playerNation).Treasury += GrandStrategy.Sim.World.BaseSystem.BuildCost;
                string built = bridge.Call("buildbase", "{\"province\":" + i + ",\"kind\":2}");
                Console.WriteLine("naval base staged: province " + i + " -> " + built.Substring(0, Math.Min(90, built.Length)));
                Save(outDir, "province-base", bridge.Call("selectprovince", "{\"id\":" + i + "}"));
                break;
            }
            // the move bar's own payload: a real army, a real destination, the engine's route and hours
            {
                // the farthest province we hold, not the first one found: a one-province hop drew a route shorter
                // than the army badge itself, and the map looked like it had no route at all
                int dest = -1;
                double bestDist = -1;
                for (int i = 0; i < world.Provinces.Length; i++)
                {
                    if (world.Provinces[i].Controller != playerNation) continue;
                    if (world.Provinces[i].Id == armed.ProvinceId) continue;
                    double dLat = map.Provinces[i].CenterLat - map.Provinces[armed.ProvinceId].CenterLat;
                    double dLon = map.Provinces[i].CenterLon - map.Provinces[armed.ProvinceId].CenterLon;
                    double dist = dLat * dLat + dLon * dLon;
                    if (dist <= bestDist) continue;
                    bestDist = dist;
                    dest = world.Provinces[i].Id;
                }
                if (dest >= 0)
                {
                    string preview = bridge.Call("movepreview", "{\"army\":" + armed.Id + ",\"province\":" + dest + "}");
                    Save(outDir, "movepreview", preview);
                    Console.WriteLine("movepreview: " + preview.Substring(0, Math.Min(160, preview.Length)));
                }
            }
            // a government that just raised taxes the hard way: the factions sheet then shows moods a decision
            // actually moved, instead of four identical defaults
            bridge.Call("tax", "{\"rate\":70}");
            Save(outDir, "factions", bridge.Call("factions", "{}"));
            // the covert sheet needs a nation to point at: if nobody is at war with us at this point in the run,
            // a real war is declared through the engine so the fixture is a state the game can actually be in
            {
                NationState self = world.Nation((byte)playerNation);
                bool atWar = self != null && self.AtWarWith.Count > 0;
                if (!atWar)
                {
                    for (int n = 1; n < world.Nations.Length; n++)
                    {
                        NationState rival = world.Nations[n];
                        if (rival == null || rival.Id == playerNation) continue;
                        int held = 0;
                        for (int p = 0; p < world.Provinces.Length; p++) if (world.Provinces[p].Owner == rival.Id) held++;
                        if (held == 0) continue;
                        string declared = bridge.Call("war", "{\"tag\":\"" + rival.Tag + "\"}");
                        Console.WriteLine("war staged for the covert sheet: " + rival.Tag + " -> " +
                            declared.Substring(0, Math.Min(80, declared.Length)));
                        break;
                    }
                }
            }
            Save(outDir, "covert", bridge.Call("covert", "{}"));
            for (int c = 0; c <= 3; c++)
            {
                string json = bridge.Call("timeline", "{\"category\":" + c + "}");
                Save(outDir, "timeline-" + c + "-first", json);
                using JsonDocument page = JsonDocument.Parse(json);
                int next = page.RootElement.GetProperty("next").GetInt32();
                if (next >= 0) Save(outDir, "timeline-" + c + "-older", bridge.Call("timeline", "{\"category\":" + c + ",\"before\":" + next + "}"));
            }
            {
                int a = -1, b = -1;
                foreach (ProvinceState province in world.Provinces)
                {
                    if (!GrandStrategy.Sim.Military.FrontSystem.IsBorder(bridge.Simulation, (byte)playerNation, province.Id)) continue;
                    foreach (int n in map.Neighbors(province.Id))
                        if (GrandStrategy.Sim.Military.FrontSystem.IsBorder(bridge.Simulation, (byte)playerNation, n)) { a = province.Id; b = n; break; }
                    if (a >= 0) break;
                }
                if (a >= 0)
                {
                    bridge.Call("frontadd", "{\"province\":" + a + "}");
                    bridge.Call("frontadd", "{\"province\":" + b + "}");
                    bridge.Call("frontactivate", "{}");
                }
                Save(outDir, "state-front", bridge.Call("state", "{}"));
                bridge.Call("frontclear", "{}");
            }

            Save(outDir, "state-armed", bridge.Call("state", "{}"));
            // an army actually on the road, part way into the next province: the marching card's coordinates are
            // the engine's answer for that tick, so this fixture has to come from a real march, not a patched state
            {
                int marchTo = -1;
                int neighbours = bridge.Simulation.Map.NeighborCount(armed.ProvinceId);
                for (int n = 0; n < neighbours && marchTo < 0; n++)
                {
                    int candidate = bridge.Simulation.Map.NeighborAt(armed.ProvinceId, n);
                    if (world.Provinces[candidate].Controller == playerNation) marchTo = candidate;
                }
                if (marchTo >= 0)
                {
                    armed.Fuel = Army.FuelCapacity;
                    bridge.Call("move", "{\"province\":" + marchTo + ",\"army\":" + armed.Id + "}");
                    int half = Math.Max(1, bridge.Simulation.Config.BaseMoveTicksPerProvince / 2);
                    for (int t = 0; t < half; t++) bridge.Call("tick", "{\"ticks\":1}");
                    Save(outDir, "state-marching", bridge.Call("state", "{}"));
                    Console.WriteLine("marching staged: army " + armed.Id + " -> province " + marchTo +
                        " progress " + armed.MoveProgress);
                }
            }
            Save(outDir, "army-armed", bridge.Call("selectarmy", "{\"id\":" + armed.Id + "}"));
            // a state that really carries armies, so the map can be driven through the tap-to-move flow
            string home = armed.ProvinceId.ToString();
            bridge.Call("recruit", "{\"province\":" + home + "}");
            bridge.Call("recruit", "{\"province\":" + home + "}");
            Save(outDir, "state-armies", bridge.Call("state", "{}"));
        }

        // Put the player's strongest army on a real border and send it in, so the catch-up report and the book
        // contain a battle that actually happened instead of an empty page.
        string warTag = args.Length >= 4 ? args[3] : "";
        string battle = ForceBattle(bridge, warTag);
        Console.WriteLine("battle: " + battle);
        string why = bridge.Call("why", "{}");
        for (int i = 0; i < 12 && why.Contains("\"empty\":true"); i++)
        {
            bridge.Call("tick", "{\"ticks\":24}");
            why = bridge.Call("why", "{}");
        }
        // The catch-up report is the offline one: run it over the first ten days of the war so the report has
        // the battles and the provinces that actually changed hands, not an empty page.
        Save(outDir, "catchup", bridge.Call("catchup", "{\"hours\":720}"));
        Save(outDir, "warscreen-losing", bridge.Call("warscreen", "{}"));
        // the same screen from the other side of the war: three of their provinces in the player's hands, so the
        // terms the simulation would sign are on the page next to the ones it still refuses
        {
            var warWorld = bridge.Simulation.World;
            var wars = warWorld.WarsOf(warWorld.PlayerNation);
            if (wars.Count > 0)
            {
                byte loser = wars[0].Defender;
                int taken = 0;
                for (int p = 0; p < warWorld.Provinces.Length && taken < 3; p++)
                {
                    if (warWorld.Provinces[p].Owner != loser) continue;
                    if (warWorld.Provinces[p].IsCapital) continue;
                    // occupied, not handed over: the score counts ground held, which is what a war produces
                    GrandStrategy.Sim.Military.CombatSystem.Occupy(bridge.Simulation, warWorld.Provinces[p],
                        warWorld.PlayerNation, loser);
                    taken++;
                }
                Console.WriteLine("warscreen staged: " + taken + " provinces taken from nation " + loser);
            }
        }
        // a few days of holding ground with nobody in it, so the war screen shows the resistance it has earned
        for (int day = 0; day < 5; day++)
            GrandStrategy.Sim.Military.OccupationResistance.Daily(bridge.Simulation);
        Save(outDir, "warscreen", bridge.Call("warscreen", "{}"));
        {
            // an ally in the bloc and a fleet on the enemy's coast, so the alliance and blockade screen has the two
            // things it is about on it; every number under them still comes from the engine
            var coalWorld = bridge.Simulation.World;
            NationState me = coalWorld.Nation(coalWorld.PlayerNation);
            var bloc = coalWorld.AllianceOf(me.Id);
            // the strongest nation that is not already fighting us: an ally with a real army behind it
            byte ally = 0;
            int best = -1;
            for (int i = 1; i < coalWorld.Nations.Length; i++)
            {
                NationState candidate = coalWorld.Nations[i];
                if (candidate == null || candidate.Id == me.Id || candidate.IsDefeated) continue;
                if (me.IsAtWarWith(candidate.Id)) continue;
                int strength = GrandStrategy.Sim.Diplomacy.AllyBetrayal.Strength(coalWorld, candidate.Id);
                if (strength <= best) continue;
                best = strength;
                ally = candidate.Id;
            }
            if (ally != 0)
            {
                if (bloc == null)
                {
                    bloc = new Alliance
                    {
                        Id = coalWorld.Alliances.Count + 900,
                        NameArabic = "تحالف " + me.NameArabic,
                        Emblem = "",
                        LeadTag = "",
                        Members = new System.Collections.Generic.List<byte> { me.Id }
                    };
                    coalWorld.Alliances.Add(bloc);
                }
                if (!bloc.Members.Contains(ally)) bloc.Members.Add(ally);
                if (!me.Allies.Contains(ally)) me.Allies.Add(ally);
                if (!coalWorld.Nation(ally).Allies.Contains(me.Id)) coalWorld.Nation(ally).Allies.Add(me.Id);
                // and it is in the war with us, the way an ally is dragged in when the fighting starts
                var coalWars = coalWorld.WarsOf(me.Id);
                if (coalWars.Count > 0)
                {
                    byte foeOfWar = coalWars[0].Other(me.Id);
                    if (!coalWorld.Nation(ally).AtWarWith.Contains(foeOfWar)) coalWorld.Nation(ally).AtWarWith.Add(foeOfWar);
                    if (!coalWorld.Nation(foeOfWar).AtWarWith.Contains(ally)) coalWorld.Nation(foeOfWar).AtWarWith.Add(ally);
                }
                Console.WriteLine("coalition ally: " + coalWorld.Nation(ally).NameArabic + " strength " + best);
            }
            // one fleet of ours on blockade at an enemy coast, so the cut is a real number
            var wars = coalWorld.WarsOf(me.Id);
            if (wars.Count > 0)
            {
                byte foe = wars[0].Other(me.Id);
                for (int p = 0; p < coalWorld.Provinces.Length; p++)
                {
                    if (coalWorld.Provinces[p].Controller != foe) continue;
                    if (bridge.Simulation.Sea.Count(p) == 0) continue;
                    coalWorld.Fleets.Add(new GrandStrategy.Sim.Military.Fleet
                    {
                        Id = 90001, Nation = me.Id, ProvinceId = p, Ships = 40,
                        Mission = GrandStrategy.Sim.Military.FleetMission.Blockade
                    });
                    Console.WriteLine("blockade fleet at province " + p);
                    break;
                }
            }
        }
        Save(outDir, "coalition", bridge.Call("coalition", "{}"));
        // a focus halfway through, so the tree shows every state on one screen: done, running, available, locked
        bridge.Call("startfocus", "{\"focus\":1}");
        bridge.Call("tick", "{\"ticks\":720}");
        Save(outDir, "focus", bridge.Call("focus", "{}"));
        {
            var claimWorld = bridge.Simulation.World;
            NationState claimPlayer = claimWorld.Nation(claimWorld.PlayerNation);
            for (int p = 0; p < claimWorld.Provinces.Length; p++)
            {
                string reason;
                if (!GrandStrategy.Sim.Diplomacy.Claims.CanClaim(bridge.Simulation, claimPlayer, claimWorld.Provinces[p], out reason))
                    continue;
                Save(outDir, "province-claim", bridge.Call("selectprovince", "{\"id\":" + p + "}"));
                Console.WriteLine("claim card: province " + p + " (" + claimWorld.Provinces[p].NameArabic + ")");
                break;
            }
        }
        {
            var cardWorld = bridge.Simulation.World;
            for (int p = 0; p < cardWorld.Provinces.Length; p++)
            {
                if (!cardWorld.Provinces[p].IsOccupied) continue;
                if (cardWorld.Provinces[p].Controller != cardWorld.PlayerNation) continue;
                // a few days of nobody standing in it, so the card shows the resistance it has earned
                for (int day = 0; day < 6; day++)
                    GrandStrategy.Sim.Military.OccupationResistance.Daily(bridge.Simulation);
                Save(outDir, "province-occupied", bridge.Call("selectprovince", "{\"id\":" + p + "}"));
                Console.WriteLine("occupied card: province " + p + " resistance " + cardWorld.Provinces[p].Resistance);
                break;
            }
        }
        Save(outDir, "log", bridge.Call("log", "{\"limit\":40}"));
        Save(outDir, "state-after-catchup", bridge.Call("state", "{}"));
        why = bridge.Call("why", "{}");
        {
            var w = bridge.Simulation.World;
            Army a = w.ArmyById(63);
            if (a != null)
                Console.WriteLine("after catch-up: army 63 at " + a.ProvinceId + " moveTarget " + a.MoveTarget +
                                  " progress " + a.MoveProgress + " strength " + a.Strength + " morale " + a.Morale);
            Console.WriteLine("province 17 controller " + w.Provinces[17].Controller + " owner " + w.Provinces[17].Owner);
        }
        Save(outDir, "why", why);
        if (richest >= 0) Save(outDir, "memory", bridge.Call("memory", "{\"province\":" + richest + "}"));
        if (richest >= 0) Save(outDir, "province-memory", bridge.Call("selectprovince", "{\"id\":" + richest + "}"));
        Save(outDir, "book", bridge.Call("book", "{}"));
        Save(outDir, "score", bridge.Call("score", "{}"));
        Save(outDir, "politics", bridge.Call("politics", "{}"));
        // the press only runs when the state produces a story: a high tax rate is one a player can set
        bridge.Call("tax", "{\"rate\":70}");
        Save(outDir, "press", bridge.Call("press", "{}"));
        // a road first, while the treasury is full, and early enough that the months of ticking finish it
        var roadWorld = bridge.Simulation.World;
        for (int p = 0; p < roadWorld.Provinces.Length; p++)
        {
            if (roadWorld.Provinces[p].Controller != roadWorld.PlayerNation) continue;
            if (roadWorld.Provinces[p].Building != 0) continue;
            string roadResult = bridge.Call("build", "{\"province\":" + p + ",\"kind\":9}");
            Console.WriteLine("road build " + p + ": " + (roadResult.Contains("\"accepted\":true") ? "accepted" : roadResult.Substring(0, Math.Min(160, roadResult.Length))));
            break;
        }

        // ports on a few of the player's own provinces, finished at once, so the customs screen has real ports
        bridge.Call("cheat", "{\"which\":1,\"value\":3000}");
        int portsBuilt = 0;
        var portWorld = bridge.Simulation.World;
        // the richest coastal provinces get the ports: a customs house is only worth what moves through it
        var portCandidates = new List<int>();
        for (int p = 0; p < portWorld.Provinces.Length; p++)
        {
            if (portWorld.Provinces[p].Controller != portWorld.PlayerNation) continue;
            if (portWorld.Provinces[p].Building != 0) continue;
            if (p >= bridge.Map.Provinces.Length || !bridge.Map.Provinces[p].IsCoastal) continue;
            portCandidates.Add(p);
        }
        portCandidates.Sort((a, b) => portWorld.Provinces[b].Wealth.CompareTo(portWorld.Provinces[a].Wealth));
        for (int i = 0; i < portCandidates.Count && portsBuilt < 4; i++)
        {
            bridge.Call("build", "{\"province\":" + portCandidates[i] + ",\"kind\":5}");
            portsBuilt++;
        }
        bridge.Call("cheat", "{\"which\":4,\"value\":8}");
        Console.WriteLine("ports built " + portsBuilt);



        // a dam on a province the player owns that has no building yet, so the water panel shows a real dam
        bridge.Call("cheat", "{\"which\":1,\"value\":3000}");
        var damWorld = bridge.Simulation.World;
        int damAt = -1;
        for (int p = 0; p < damWorld.Provinces.Length; p++)
        {
            if (damWorld.Provinces[p].Controller != damWorld.PlayerNation) continue;
            if (damWorld.Provinces[p].Building != 0) continue;
            damAt = p; break;
        }
        if (damAt >= 0) Console.WriteLine("dam build " + damAt + ": " + bridge.Call("build", "{\"province\":" + damAt + ",\"kind\":12}"));
        // twelve months of prices so the bank chart is drawn from real readings, not an empty line
        for (int month = 0; month < 12; month++) bridge.Call("tick", "{\"ticks\":720}");
        Save(outDir, "bank", bridge.Call("bank", "{}"));
        Save(outDir, "resources", bridge.Call("resources", "{}"));
        Save(outDir, "water", bridge.Call("water", "{}"));
        Save(outDir, "customs", bridge.Call("customs", "{}"));
        int editorAt = damAt >= 0 ? damAt : richest;
        if (editorAt >= 0) Save(outDir, "editor", bridge.Call("editor", "{\"province\":" + editorAt + "}"));
        Save(outDir, "society", bridge.Call("society", "{}"));
        Save(outDir, "characters", bridge.Call("characters", "{}"));
        // a finished civilian factory so the industry screen has something to convert
        bridge.Call("cheat", "{\"which\":1,\"value\":2000}");
        var industryWorld = bridge.Simulation.World;
        for (int p = 0; p < industryWorld.Provinces.Length; p++)
        {
            if (industryWorld.Provinces[p].Controller != industryWorld.PlayerNation) continue;
            if (industryWorld.Provinces[p].Building != 0) continue;
            bridge.Call("build", "{\"province\":" + p + ",\"kind\":3}");
            break;
        }
        bridge.Call("cheat", "{\"which\":4,\"value\":1}");
        Save(outDir, "industry", bridge.Call("industry", "{}"));
        Save(outDir, "infrastructure", bridge.Call("infrastructure", "{}"));
        Save(outDir, "card", bridge.Call("card", "{}"));
        // one province changes hands through the real editor command, so the people's memory has something true in it
        int israel = bridge.Map.FindNationByTag("ISR");
        if (israel > 0)
        {
            var memoryWorld = bridge.Simulation.World;
            for (int p = 0; p < memoryWorld.Provinces.Length; p++)
            {
                if (memoryWorld.Provinces[p].Controller != memoryWorld.PlayerNation) continue;
                if (memoryWorld.Provinces[p].IsCapital) continue;
                bridge.Call("setowner", "{\"province\":" + p + ",\"nation\":" + israel + "}");
                break;
            }
        }
        Save(outDir, "memory-people", bridge.Call("memory-people", "{}"));
        Save(outDir, "unrest", bridge.Call("unrest", "{}"));
        Save(outDir, "state-later", bridge.Call("state", "{}"));

        Console.WriteLine("wrote fixtures to " + outDir + " (era " + bridge.Era + ")");
        return 0;
    }

    /// <summary>
    /// Finds an enemy province on the player's border, walks the strongest army to the border province next to it,
    /// then orders it across. Two moves with time between them, because a march is a real march in this game.
    /// </summary>
    private static string ForceBattle(GameBridge bridge, string preferredTag)
    {
        var world = bridge.Simulation.World;
        ProvinceMap map = bridge.Map;
        byte player = world.PlayerNation;

        int borderFrom = -1, enemyProvince = -1;
        byte enemy = 0;
        for (int p = 0; p < world.Provinces.Length && enemyProvince < 0; p++)
        {
            if (world.Provinces[p].Owner != player) continue;
            int[] near = map.Neighbors(p);
            for (int i = 0; i < near.Length; i++)
            {
                ProvinceState province = world.Provinces[near[i]];
                byte owner = province.Controller != 0 ? province.Controller : province.Owner;
                if (owner == 0 || owner == player) continue;
                NationState other = world.Nation(owner);
                if (other == null) continue;
                if (world.Nation(player).IsAlliedWith(owner)) continue;
                borderFrom = p;
                enemyProvince = near[i];
                enemy = owner;
                break;
            }
        }
        if (enemyProvince < 0) return "no enemy province on the player's border";

        Army best = null;
        for (int i = 0; i < world.Armies.Count; i++)
        {
            Army army = world.Armies[i];
            if (army.Nation != player) continue;
            if (best == null || army.Strength > best.Strength) best = army;
        }
        if (best == null) return "player has no army";

        NationState enemyNation = world.Nation(enemy);
        if (!world.Nation(player).IsAtWarWith(enemy))
            bridge.Call("war", "{\"tag\":\"" + enemyNation.Tag + "\"}");

        if (best.ProvinceId != borderFrom)
        {
            bool arrived = MarchTo(bridge, best, borderFrom);
            Console.WriteLine("march to border " + borderFrom + ": " + (arrived ? "arrived" : "did not arrive") + " (now at " + best.ProvinceId + ")");
        }
        string move = bridge.Call("move", "{\"army\":" + best.Id + ",\"province\":" + enemyProvince + "}");
        Console.WriteLine("army " + best.Id + " at " + best.ProvinceId + " ordered into " + enemyNation.Tag +
                          " province " + enemyProvince + " accepted=" + move.Contains("\"accepted\":true"));
        return "army " + best.Id + " -> " + enemyNation.Tag + " province " + enemyProvince + " (from " + borderFrom + ")";
    }

    /// <summary>Walks an army one province at a time along friendly ground, because a move order is one hop.</summary>
    private static bool MarchTo(GameBridge bridge, Army army, int target)
    {
        for (int hop = 0; hop < 60; hop++)
        {
            if (army.ProvinceId == target) return true;
            int next = NextHop(bridge, army.ProvinceId, target);
            if (next < 0) return false;
            string response = bridge.Call("move", "{\"army\":" + army.Id + ",\"province\":" + next + "}");
            if (!response.Contains("\"accepted\":true"))
            {
                Console.WriteLine("  hop " + army.ProvinceId + " -> " + next + " rejected: " + Truncate(response));
                return false;
            }
            for (int tick = 0; tick < 12 && army.ProvinceId != next; tick++) bridge.Call("tick", "{\"ticks\":24}");
        }
        return army.ProvinceId == target;
    }

    private static string Truncate(string text)
    {
        int index = text.IndexOf("\"message\"", StringComparison.Ordinal);
        return index > 0 ? text.Substring(index, Math.Min(90, text.Length - index)) : text.Substring(0, Math.Min(90, text.Length));
    }

    private static int NextHop(GameBridge bridge, int from, int target)
    {
        var world = bridge.Simulation.World;
        ProvinceMap map = bridge.Map;
        byte player = world.PlayerNation;
        Dictionary<int, int> parent = new Dictionary<int, int>();
        Queue<int> queue = new Queue<int>();
        parent[from] = -1;
        queue.Enqueue(from);
        while (queue.Count > 0)
        {
            int current = queue.Dequeue();
            if (current == target)
            {
                int node = current;
                while (parent[node] != from && parent[node] != -1) node = parent[node];
                return node == from ? -1 : node;
            }
            int[] near = map.Neighbors(current);
            for (int i = 0; i < near.Length; i++)
            {
                int neighbour = near[i];
                if (parent.ContainsKey(neighbour)) continue;
                byte owner = world.Provinces[neighbour].Owner;
                if (owner != player && neighbour != target) continue;
                parent[neighbour] = current;
                queue.Enqueue(neighbour);
            }
        }
        return -1;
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
