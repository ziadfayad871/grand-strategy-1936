using GrandStrategy.Sim.Ai;
using System;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.World;

internal static class Diag
{
    public static int Run(string mapPath)
    {
        ProvinceMap map = ProvinceMap.Load(mapPath);
        byte egy = Tag(map, "EGY"), lby = Tag(map, "LBY");
        Simulation sim = Simulation.CreateNew(map, 2026UL, new SimulationConfig(), egy);
        sim.World.Paused = false;
        byte isr = Tag(map, "ISR");
        var res = sim.Apply(new SimCommand(CommandType.DeclareWar, egy, sim.World.Tick, isr));
        Console.WriteLine("declare ISR: " + res.Outcome + " atWar=" + sim.World.Nations[egy].IsAtWarWith(isr));
        Console.WriteLine("at war? " + sim.World.Nations[egy].IsAtWarWith(lby));
        for (int day = 0; day < 60; day++)
        {
            sim.World.Paused = false;
            sim.AdvanceTo(sim.World.Tick + GameTime.TicksPerDay, false);
            if (day % 5 == 0 || day < 3)
            {
                int lbyArmies = 0, moving = 0; string sample = "";
                for (int i = 0; i < sim.World.Armies.Count; i++)
                {
                    Army a = sim.World.Armies[i];
                    if (a.Nation != lby) continue;
                    lbyArmies++;
                    if (a.MoveTarget >= 0) { moving++; if (sample.Length < 60) sample += a.ProvinceId + "->" + a.MoveTarget + " "; }
                }
                int owned = 0, changed = 0;
                for (int i = 0; i < sim.World.Provinces.Length; i++)
                {
                    if (sim.World.Provinces[i].Controller == lby) owned++;
                    if (sim.World.Provinces[i].Owner != map.Provinces[i].NationId) changed++;
                }
                Console.WriteLine("day " + day + " lbyArmies=" + lbyArmies + " moving=" + moving + " lbyOwns=" + owned + " changed=" + changed + " " + sample);
            }
        }
        int battles = 0, occ = 0, wars = 0;
        var evs = sim.World.Events.Between(0, sim.World.Tick);
        for (int i = 0; i < evs.Count; i++)
        {
            if (!evs[i].Visibility.IsVisibleTo(egy)) continue;
            if (evs[i].Type == GrandStrategy.Sim.Events.EventType.BattleFought) battles++;
            if (evs[i].Type == GrandStrategy.Sim.Events.EventType.ProvinceOccupied) occ++;
            if (evs[i].Type == GrandStrategy.Sim.Events.EventType.WarDeclared) wars++;
        }
        Console.WriteLine("visible to player: wars=" + wars + " occupations=" + occ + " battles=" + battles);
        int shown = 0;
        for (int i = sim.World.Decisions.Count - 1; i >= 0 && shown < 2; i--)
        {
            DecisionRecord r = sim.World.Decisions.All[i];
            if (r.Nation != lby) continue;
            shown++;
            Console.WriteLine("chosen action=" + r.Action + " target=" + r.TargetProvince + "/" + r.TargetNation + " score=" + r.Score.ToString("0.0"));
            for (int a = 0; a < r.Alternatives.Length; a++)
                Console.WriteLine("   alt " + r.Alternatives[a].Action + " prov=" + r.Alternatives[a].TargetProvince + " score=" + r.Alternatives[a].Score.ToString("0.0"));
        }
        Console.WriteLine("records=" + sim.World.Decisions.Count + " lbyAtWarWith=" + sim.World.Nations[lby].AtWarWith.Count + " playerAtWar=" + sim.World.Nations[egy].AtWarWith.Count);
        return 0;
    }

    private static byte Tag(ProvinceMap map, string tag)
    {
        for (int i = 0; i < map.Nations.Length; i++)
            if (string.Equals(map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return map.Nations[i].Id;
        throw new InvalidOperationException("no nation " + tag);
    }
}
