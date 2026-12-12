using System;
using System.Collections.Generic;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.CatchUp;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Core;
using GrandStrategy.Sim.Economy;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.Military;
using GrandStrategy.Sim.Science;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Presentation
{
    /// <summary>
    /// The one place that turns the simulation into what a screen needs. The phone's WebView calls this through a
    /// javascript bridge and the fixture dump calls the same methods, so what a screenshot shows is what the phone
    /// shows. Nothing here changes state except the documented commands, and every command goes through
    /// Simulation.Apply, so the presentation layer can never invent a rule.
    /// </summary>
    public sealed class GameBridge
    {
        private static readonly JsonSerializerOptions Options = new JsonSerializerOptions
        {
            Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping
        };

        private byte[] _mapBytes;
        private ProvinceMap _map;
        private readonly SimulationConfig _config = new SimulationConfig();
        private Simulation _sim;
        private byte[] _lastSave;
        private string _lastMessage = "";

        public GameBridge(byte[] mapBytes)
        {
            if (mapBytes == null || mapBytes.Length == 0) throw new ArgumentException("no map bytes");
            _mapBytes = mapBytes;
            _map = ProvinceMap.FromBytes(mapBytes);
        }

        public string Era { get { return _map.Era; } }

        /// <summary>Switches the scenario the bridge plays. The simulation is rebuilt on the next newgame, so a
        /// half-played campaign can never be carried into a different map.</summary>
        public void UseMap(byte[] mapBytes)
        {
            if (mapBytes == null || mapBytes.Length == 0) return;
            if (_map != null && _mapBytes != null && mapBytes.Length == _mapBytes.Length && SameBytes(mapBytes, _mapBytes)) return;
            _mapBytes = mapBytes;
            _map = ProvinceMap.FromBytes(mapBytes);
            _sim = null;
            _lastSave = null;
        }

        private static bool SameBytes(byte[] a, byte[] b)
        {
            if (a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
            return true;
        }

        public ProvinceMap Map { get { return _map; } }

        public Simulation Simulation { get { return _sim; } }

        public byte[] LastSave { get { return _lastSave; } }

        public string Call(string method, string argsJson)
        {
            Dictionary<string, object> args = ParseArgs(argsJson);
            switch ((method ?? "").Trim().ToLowerInvariant())
            {
                case "boot": return Json(Boot());
                case "newgame": return Json(NewGame(Str(args, "tag"), Bool(args, "cheats"), Int(args, "difficulty", Difficulty.Normal)));
                case "setcheats": return Json(SetCheats(Bool(args, "on")));
                case "difficulty": return Json(DifficultyRows());
                case "state": return Json(StateResponse());
                case "tick": return Json(Tick(Int(args, "ticks", 1)));
                case "speed": return Json(SetSpeed(Int(args, "speed", 2)));
                case "pause": return Json(SetPaused(true));
                case "resume": return Json(SetPaused(false));
                case "selectprovince": return Json(ProvincePanel(Int(args, "id", -1)));
                case "countrypanel": return Json(CountryPanel(Str(args, "tag")));
                case "relations": return Json(Command(CommandType.ImproveRelations, NationByTag(Str(args, "tag")), -1));
                case "propaganda": return Json(Command(CommandType.Propaganda, NationByTag(Str(args, "tag")), -1));
                case "demand": return Json(Command(CommandType.DemandSubmission, NationByTag(Str(args, "tag")), -1, -1, Int(args, "kind", (int)SubjectKind.Vassal)));
                case "embassy": return Json(Command(CommandType.OpenEmbassy, NationByTag(Str(args, "tag")), -1));
                case "closeembassy": return Json(Command(CommandType.CloseEmbassy, NationByTag(Str(args, "tag")), -1));
                case "mediate": return Json(Command(CommandType.Mediate, NationByTag(Str(args, "tag")), -1, -1, Int(args, "by", 0)));
                case "election": return Json(Command(CommandType.CallElection, 0, -1));
                case "selectarmy": return Json(ArmyPanel(Int(args, "id", -1)));
                case "movepreview": return Json(MovePreview(Int(args, "army", -1), Int(args, "province", -1)));
                case "move": return Json(Command(CommandType.MoveArmy, 0, Int(args, "province", -1), Int(args, "army", -1)));
                case "stop": return Json(Command(CommandType.StopArmy, 0, -1, Int(args, "army", -1)));
                case "pace": return Json(Command(CommandType.SetPace, 0, -1, Int(args, "army", -1), Int(args, "fast", 0)));
                case "roads": return Json(Command(CommandType.SetRoads, 0, -1, Int(args, "army", -1), Int(args, "on", 1)));
                case "cyber": return Json(Command(CommandType.CyberAttack, NationByTag(Str(args, "tag")), -1, -1, 0, Int(args, "kind", 0)));
                case "factions": return Json(FactionsPanel());
                case "covert": return Json(CovertPanel(Str(args, "tag")));
                case "setstance": return Json(Command(CommandType.SetStance, 0, -1, Int(args, "army", -1), Int(args, "stance", 0)));
                case "recruit": return Json(Command(CommandType.RecruitArmy, 0, Int(args, "province", -1), -1, Int(args, "strength", 0), Int(args, "general", 0)));
                case "recruitquote": return Json(RecruitQuotePayload(Int(args, "strength", 0)));
                case "war": return Json(Command(CommandType.DeclareWar, NationByTag(Str(args, "tag")),
                    Int(args, "province", -1), -1, 0, Int(args, "goal", (int)GrandStrategy.Sim.World.WarGoal.Conquest)));
                case "claim": return Json(Command(CommandType.ClaimProvince, 0, Int(args, "province", -1)));
                case "truce": return Json(Command(CommandType.OfferPeace, NationByTag(Str(args, "tag")), -1, -1,
                    (int)GrandStrategy.Sim.Diplomacy.PeaceTerm.Truce));
                case "warscreen": return Json(WarPanel());
                case "coalition": return Json(CoalitionPanel());
                case "focus": return Json(FocusPanel());
                case "startfocus": return Json(Command(CommandType.StartFocus, 0, -1, -1, 0, Int(args, "focus", 0)));
                case "sanction": return Json(Command(CommandType.ImposeSanctions, NationByTag(Str(args, "tag")), -1));
                case "liftsanction": return Json(Command(CommandType.LiftSanctions, NationByTag(Str(args, "tag")), -1));
                case "tradepact": return Json(Command(CommandType.SignTradePact, NationByTag(Str(args, "tag")), -1));
                case "courtcase": return Json(Command(CommandType.FileCourtCase, NationByTag(Str(args, "tag")), -1));
                case "suppress": return Json(Command(CommandType.SuppressUnrest, 0, Int(args, "province", -1)));
                case "unrest": return Json(UnrestPanel());
                case "split": return Json(Command(CommandType.SplitArmy, 0, -1, Int(args, "army", -1), Int(args, "share", 50)));
                case "peace": return Json(Command(CommandType.OfferPeace, NationByTag(Str(args, "tag")), -1));
                case "alliance": return Json(Command(CommandType.ProposeAlliance, NationByTag(Str(args, "tag")), -1));
                case "spy": return Json(Command(CommandType.RunSpyMission, NationByTag(Str(args, "tag")), -1, -1, 0, Int(args, "mission", 0)));
                case "assigngeneral": return Json(Command(CommandType.AssignGeneral, 0, -1, Int(args, "army", -1), 0, Int(args, "general", -1)));
                case "tax": return Json(Command(CommandType.SetTaxRate, 0, -1, -1, Int(args, "rate", 40)));
                case "government": return Json(Command(CommandType.SetGovernment, 0, -1, -1, Int(args, "kind", 0)));
                case "minister": return Json(Command(CommandType.AppointMinister, 0, -1, -1, Int(args, "portfolio", 0)));
                case "build": return Json(Command(CommandType.BuildBuilding, 0, Int(args, "province", -1), -1, Int(args, "kind", 0)));
                case "selecttoggle": return Json(Command(CommandType.ToggleSelectProvince, 0, Int(args, "province", -1)));
                case "clearselection": return Json(Command(CommandType.ClearSelection, 0, -1));
                case "selectset": return Json(SelectSet(Str(args, "ids")));
                case "alliancescreen": return Json(AlliancePanel());
                case "organizations": return Json(OrganizationPanel());
                case "debts": return Json(DebtPanel());
                case "lend": return Json(Command(CommandType.LendToNation, NationByTag(Str(args, "tag")), -1, -1,
                    Int(args, "amount", 100), Int(args, "rate", 60)));
                case "imfloan": return Json(Command(CommandType.TakeImfLoan, 0, -1, -1, Int(args, "amount", 200)));
                case "buildbase": return Json(Command(CommandType.BuildBase, 0, Int(args, "province", -1), -1, Int(args, "kind", 1)));
                case "requestbase":
                {
                    // no province named: the card asks for a base in their capital, which is the ground a host
                    // can actually hand over without giving away a border province
                    int host = NationByTag(Str(args, "tag"));
                    int where = Int(args, "province", -1);
                    if (where < 0 && host >= 0) where = _sim.World.Nation((byte)host).CapitalProvince;
                    return Json(Command(CommandType.RequestBase, host, where, -1, Int(args, "kind", 1)));
                }
                case "closebase": return Json(Command(CommandType.CloseBase, 0, Int(args, "province", -1)));
                case "bases": return Json(BasesPanel(Int(args, "province", -1)));
                case "fleets": return Json(FleetsPanel(Int(args, "province", -1)));
                case "air": return Json(AirPanel(Int(args, "province", -1)));
                case "research": return Json(ResearchPanel());
                case "armies": return Json(ArmiesPanel());
                case "provinces": return Json(ProvincesPanel());
                case "startresearch": return Json(Command(CommandType.StartResearch, 0, -1, -1, Int(args, "tech", 0)));
                case "buildair": return Json(Command(CommandType.BuildAirWing, 0, Int(args, "province", -1)));
                case "airmission": return Json(Command(CommandType.SetAirMission, 0, -1, Int(args, "wing", -1), Int(args, "mission", 1)));
                case "disbandair": return Json(Command(CommandType.DisbandAirWing, 0, -1, Int(args, "wing", -1)));
                case "buildfleet": return Json(Command(CommandType.BuildFleet, 0, Int(args, "province", -1)));
                case "movefleet": return Json(Command(CommandType.MoveFleet, 0, Int(args, "province", -1), Int(args, "fleet", -1)));
                case "fleetmission": return Json(Command(CommandType.SetFleetMission, 0, -1, Int(args, "fleet", -1), Int(args, "mission", 1)));
                case "disbandfleet": return Json(Command(CommandType.DisbandFleet, 0, -1, Int(args, "fleet", -1)));
                case "invite": return Json(Command(CommandType.InviteAlliance, NationByTag(Str(args, "tag")), -1));
                case "aid": return Json(Command(CommandType.AidAlly, NationByTag(Str(args, "tag")), -1, -1,
                    Int(args, "amount", 40), Int(args, "kind", 0)));
                case "batchbuild": return Json(Command(CommandType.BatchBuild, 0, -1, -1, Int(args, "kind", 0)));
                case "fort": return Json(Command(CommandType.BuildFortification, 0, Int(args, "province", -1)));
                case "automation": return Json(Command(CommandType.ToggleAutomation, 0, -1, -1, Int(args, "which", 1)));
                case "reserve": return Json(SetReserve(Int(args, "amount", 60)));
                case "merge": return Json(Command(CommandType.MergeArmies, 0, -1, Int(args, "army", -1), Int(args, "into", -1)));
                case "disband": return Json(Command(CommandType.DisbandArmy, 0, -1, Int(args, "army", -1)));
                case "acceptpeace": return Json(Command(CommandType.AcceptPeace, NationByTag(Str(args, "tag")), -1));
                case "acceptalliance": return Json(Command(CommandType.AcceptAlliance, NationByTag(Str(args, "tag")), -1));
                case "breaktreaty": return Json(Command(CommandType.BreakTreaty, NationByTag(Str(args, "tag")), -1));
                case "tribute": return Json(Command(CommandType.OfferTribute, NationByTag(Str(args, "tag")), -1, -1, Int(args, "amount", 100)));
                case "rebels": return Json(Command(CommandType.FundRebels, NationByTag(Str(args, "tag")), -1, -1, Int(args, "budget", 50)));
                case "submit": return Json(Command(CommandType.DemandSubmission, NationByTag(Str(args, "tag")), -1, -1, Int(args, "kind", 1)));
                case "fundnuclear": return Json(Command(CommandType.FundNuclearProgramme, 0, -1));
                case "tanks": return Json(Command(CommandType.BuyTanks, 0, -1, Int(args, "army", -1)));
                case "planes": return Json(Command(CommandType.BuyPlanes, 0, -1, Int(args, "army", -1)));
                case "nukestrike": return Json(Command(CommandType.NuclearStrike, 0, Int(args, "province", -1)));
                case "acceptsubmission": return Json(Command(CommandType.AcceptSubmission, 0, -1));
                case "refusepeace": return Json(Command(CommandType.RefusePeace, 0, -1));
                case "cheat": return Json(Cheat(Int(args, "which", 0), Int(args, "value", 0)));
                case "peacetribute": return Json(Command(CommandType.OfferPeace, NationByTag(Str(args, "tag")), -1, -1, (int)GrandStrategy.Sim.Diplomacy.PeaceTerm.Tribute, Int(args, "amount", 100)));
                case "peacecede": return Json(Command(CommandType.OfferPeace, NationByTag(Str(args, "tag")), Int(args, "province", -1), -1, (int)GrandStrategy.Sim.Diplomacy.PeaceTerm.CedeProvince));
                case "refusesubmission": return Json(Command(CommandType.RefuseSubmission, 0, -1));
                case "why": return Json(WhyPanel());
                case "politics": return Json(PoliticsPanel());
                case "press": return Json(PressPanel());
                case "bank": return Json(BankPanel());
                case "resources": return Json(ResourcesPanel());
                case "water": return Json(WaterPanel());
                case "customs": return Json(CustomsPanel());
                case "editor": return Json(EditorPanel(Int(args, "province", -1)));
                case "society": return Json(SocietyPanel());
                case "characters": return Json(CharactersPanel());
                case "industry": return Json(IndustryPanel());
                case "infrastructure": return Json(InfrastructurePanel());
                case "card": return Json(CardPanel());
                case "memory-people": return Json(PeopleMemoryPanel());
                case "answercard":
                    return Json(Command(CommandType.AnswerCard, 0, -1, -1, Int(args, "option", 0)));
                case "convert":
                    return Json(Command(CommandType.ConvertFactory, 0, Int(args, "province", -1)));
                case "gift":
                    return Json(Command(CommandType.GiftCharacter, 0, -1, -1, Int(args, "which", 1), Int(args, "id", 0)));
                case "spend":
                    return Json(Command(CommandType.SetSocietySpend, 0, -1, -1, Int(args, "which", 1), Int(args, "value", 10)));
                case "setowner":
                    return Json(Command(CommandType.SetProvinceOwner, 0, Int(args, "province", -1), -1, Int(args, "nation", 0)));
                case "setstats":
                    return Json(Command(CommandType.SetProvinceStats, 0, Int(args, "province", -1), -1,
                        Int(args, "wealth", 0), Int(args, "population", 0)));
                case "tariff": return Json(Command(CommandType.SetTariff, 0, -1, -1, Int(args, "rate", 15)));
                case "interest": return Json(Command(CommandType.SetInterestRate, 0, -1, -1, Int(args, "rate", 8)));
                case "addresspress": return Json(Command(CommandType.AddressPress, 0, -1));
                case "muzzlepress": return Json(Command(CommandType.MuzzlePress, 0, -1));
                case "missiles": return Json(MissilesPanel());
                case "buildmissile": return Json(Command(CommandType.BuildMissile, 0, -1, -1, Int(args, "kind", 1)));
                case "launchmissile": return Json(Command(CommandType.LaunchMissile, 0, Int(args, "province", -1)));
                case "diplomacy": return Json(DiplomacyPanel());
                case "catchup": return Json(CatchUp(Int(args, "hours", 9)));
                case "book": return Json(Book());
                case "frontadd": return Json(Command(CommandType.AddFrontTile, 0, Int(args, "province", -1)));
                case "frontactivate": return Json(Command(CommandType.ActivateFront, 0, -1));
                case "frontclear": return Json(Command(CommandType.ClearFront, 0, -1));
                case "timeline": return Json(Timeline(Int(args, "category", 0), Int(args, "before", -1)));
                case "log": return Json(Log(Int(args, "limit", 40)));
                case "score": return Json(Score());
                case "perf": return Json(PerfProbeState(Bool(args, "on")));
                case "memory": return Json(Memory(Int(args, "province", -1)));
                case "save": return Json(SaveGame());
                case "load": return Json(LoadGame());
                case "map": return Json(new Dictionary<string, object>
                {
                    { "ok", true }, { "kind", "map" }, { "era", _map.Era },
                    { "base64", Convert.ToBase64String(_mapBytes) }
                });
                default: return Json(Error("unknown method " + method));
            }
        }

        // ------------------------------------------------------------------ setup

        private Dictionary<string, object> Boot()
        {
            List<object> nations = new List<object>();
            int[] counts = _map.CountProvincesPerNation();
            for (int i = 0; i < _map.Nations.Length; i++)
            {
                NationDefinition nation = _map.Nations[i];
                if (counts[nation.Id] == 0) continue;
                nations.Add(new Dictionary<string, object>
                {
                    { "tag", nation.Tag },
                    { "name", nation.Name },
                    { "nameArabic", nation.NameArabic },
                    { "color", Color(nation) },
                    { "provinces", counts[nation.Id] }
                });
            }
            nations.Sort((a, b) => ((int)((Dictionary<string, object>)b)["provinces"]).CompareTo((int)((Dictionary<string, object>)a)["provinces"]));
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "boot" }, { "era", _map.Era },
                { "year", GameTime.DefaultStartYear.ToString() },
                { "nations", nations }
            };
        }

        /// <summary>The three levels with the numbers the simulation actually applies, so the screen can print them.</summary>
        private static Dictionary<string, object> DifficultyRows()
        {
            List<object> rows = new List<object>();
            for (byte level = 0; level < Difficulty.Count; level++)
            {
                rows.Add(new Dictionary<string, object>
                {
                    { "level", level },
                    { "name", Difficulty.Name(level) },
                    { "playerIncome", Difficulty.PlayerIncome(level) },
                    { "aiIncome", Difficulty.AiIncome(level) },
                    { "aiAggression", Difficulty.AiAggression(level) },
                    { "playerManpower", Difficulty.PlayerManpower(level) }
                });
            }
            return new Dictionary<string, object> { { "ok", true }, { "kind", "difficulty" }, { "levels", rows }, { "count", Difficulty.Count } };
        }


        /// <summary>Turns the console on or off inside the world that is already running: the setting is a switch
        /// the player owns, not a property of how the campaign was created.</summary>
        private Dictionary<string, object> SetCheats(bool on)
        {
            if (_sim == null) return Error("no game running");
            _sim.World.CheatsEnabled = on;
            Dictionary<string, object> payload = StatePayload();
            payload["message"] = on ? "Cheats on. The console is open." : "Cheats off. The console is locked.";
            return payload;
        }

        /// <summary>The bill for one recruitment order, before it is given.</summary>
        private Dictionary<string, object> RecruitQuotePayload(int strength)
        {
            if (_sim == null) return Error("no game running");
            int treasury, manpower;
            GrandStrategy.Sim.Engine.Simulation.RecruitQuote(_config, strength, out treasury, out manpower);
            NationState player = _sim.World.Nation(_sim.World.PlayerNation);
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "recruitquote" },
                { "strength", strength > 0 ? strength : _config.StartingArmyStrength },
                { "max", _config.MaxRecruitPerOrder },
                { "treasury", treasury }, { "manpower", manpower },
                { "affordable", player != null && player.Treasury >= treasury && player.Manpower >= manpower },
                { "generals", FreeGenerals() }
            };
        }

        /// <summary>The commanders that could lead a new army: his, and not already leading one.</summary>
        private List<object> FreeGenerals()
        {
            List<object> rows = new List<object>();
            WorldState world = _sim.World;
            for (int g = 0; g < world.Generals.Count; g++)
            {
                General general = world.Generals[g];
                if (general.Nation != world.PlayerNation) continue;
                bool taken = false;
                for (int a = 0; a < world.Armies.Count; a++) if (world.Armies[a].GeneralId == general.Id) taken = true;
                if (taken) continue;
                rows.Add(new Dictionary<string, object>
                {
                    { "id", general.Id }, { "name", general.NameKey }, { "skill", general.Skill }, { "loyalty", general.Loyalty }
                });
            }
            return rows;
        }

        private Dictionary<string, object> NewGame(string tag, bool cheats, int difficulty)
        {
            byte nation = NationByTag(tag);
            if (nation == 0) return Error("no such nation: " + tag);
            ulong seed = 1936UL;
            if (int.TryParse((_map.Era ?? "").Trim(), out int year)) seed = (ulong)year;
            _sim = Simulation.CreateNew(_map, seed, _config, nation);
            _sim.World.Paused = true;
            _sim.World.CheatsEnabled = cheats;
            _sim.World.DifficultyLevel = (byte)(difficulty >= 0 && difficulty < Difficulty.Count ? difficulty : Difficulty.Normal);
            return StateResponse();
        }

        // ------------------------------------------------------------------ state

        private Dictionary<string, object> StateResponse()
        {
            if (_sim == null) return Error("no game running");
            return new Dictionary<string, object> { { "ok", true }, { "kind", "state" }, { "state", StatePayload() } };
        }

        /// <summary>The provinces a base actually reaches, straight from the supply system's own naval reach.</summary>
        private List<int> ReachOf(GrandStrategy.Sim.World.MilitaryBase site)
        {
            List<int> reach = new List<int>();
            if (_sim == null || site == null) return reach;
            if (site.Kind != GrandStrategy.Sim.World.BaseKind.Naval) return reach;
            List<int> lanes = GrandStrategy.Sim.World.BaseSystem.NavalRange(_sim, site.ProvinceId);
            for (int i = 0; i < lanes.Count; i++) reach.Add(lanes[i]);
            return reach;
        }

        private Dictionary<string, object> StatePayload()
        {
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            int[] counts = new int[_map.Nations.Length];
            for (int i = 0; i < world.Provinces.Length; i++) counts[world.Provinces[i].Owner]++;

            byte[] owners = new byte[world.Provinces.Length];
            byte[] controllers = new byte[world.Provinces.Length];
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                owners[i] = world.Provinces[i].Owner;
                controllers[i] = world.Provinces[i].Controller;
            }

            // Only the armies a player can actually see: their own, and any standing on their own ground.
            // Sending every army in the world would put a few hundred kilobytes through the bridge on every tick.
            // every base on the map, ours and theirs: a base is ground you can see, not a line in a list
            List<object> bases = new List<object>();
            for (int b = 0; b < world.Bases.Count; b++)
            {
                GrandStrategy.Sim.World.MilitaryBase site = world.Bases[b];
                NationState holder = world.Nation(site.Owner);
                NationState host = world.Nation(site.Host);
                bases.Add(new Dictionary<string, object>
                {
                    { "province", site.ProvinceId },
                    { "kind", site.Kind },
                    { "kindName", GrandStrategy.Sim.World.BaseKind.Name(site.Kind) },
                    { "tag", holder != null ? holder.Tag : "" },
                    { "hostTag", host != null ? host.Tag : "" },
                    { "mine", site.Owner == world.PlayerNation },
                    { "granted", site.Granted },
                    // the reach the engine actually projects from this base: the same lane list the supply pass
                    // walks, so the ring on the map is the engine's answer and not a number typed in the page
                    { "reach", ReachOf(site) }
                });
            }
            List<object> armies = new List<object>();
            int foreign = 0;
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                bool mine = army.Nation == world.PlayerNation;
                bool onOurGround = army.ProvinceId >= 0 && army.ProvinceId < world.Provinces.Length &&
                                   world.Provinces[army.ProvinceId].Owner == world.PlayerNation;
                if (!mine && !onOurGround) { foreign++; continue; }
                NationState owner = world.Nation(army.Nation);
                // where the army actually is, not only which province it left: the card prints these while it
                // marches, and the marker on the map is put on the same point
                double posLon, posLat;
                bool hasPos = GrandStrategy.Sim.Military.MovementSystem.PositionOf(_sim, army, out posLon, out posLat);
                armies.Add(new Dictionary<string, object>
                {
                    { "lon", hasPos ? Math.Round(posLon, 4) : 0.0 },
                    { "lat", hasPos ? Math.Round(posLat, 4) : 0.0 },
                    { "tanks", army.Tanks },
                    { "planes", army.Planes },
                    { "id", army.Id },
                    { "nation", army.Nation },
                    { "tag", owner != null ? owner.Tag : "" },
                    { "province", army.ProvinceId },
                    { "strength", army.Strength },
                    { "fuel", army.Fuel },
                    { "morale", army.Morale },
                    { "moveTarget", army.MoveTarget },
                    { "progress", army.MoveProgress },
                    { "mine", army.Nation == world.PlayerNation },
                    { "stance", (int)army.Stance },
                    { "stanceArabic", GrandStrategy.Sim.Military.StanceSystem.NameArabic(army.Stance) },
                    { "useRoads", army.UseRoads },
                    { "equipmentArabic", EquipmentArabic(army) },
                    { "typeArabic", ArmyTypeArabic(army) }
                });
            }

            List<object> atWar = new List<object>();
            List<object> allies = new List<object>();
            if (player != null)
            {
                for (int i = 0; i < player.AtWarWith.Count; i++)
                {
                    NationState other = world.Nation(player.AtWarWith[i]);
                    if (other != null) atWar.Add(other.Tag);
                }
                for (int i = 0; i < player.Allies.Count; i++)
                {
                    NationState other = world.Nation(player.Allies[i]);
                    if (other != null) allies.Add(other.Tag);
                }
            }

            List<object> relations = new List<object>();
            if (player != null)
            {
                // The diplomacy sheet lists the nations a player can act on: everyone sharing a border, plus
                // anyone already at war or allied. Sending all 236 would be most of the payload for no gain.
                HashSet<int> seen = new HashSet<int>();
                for (int i = 0; i < world.Provinces.Length; i++)
                {
                    ProvinceState province = world.Provinces[i];
                    if (province.Owner != player.Id) continue;
                    int[] neighbours = _map.Neighbors(i);
                    for (int n = 0; n < neighbours.Length; n++)
                    {
                        int other = world.Provinces[neighbours[n]].Owner;
                        if (other != player.Id && other > 0) seen.Add(other);
                    }
                }
                for (int i = 0; i < player.AtWarWith.Count; i++) seen.Add(player.AtWarWith[i]);
                for (int i = 0; i < player.Allies.Count; i++) seen.Add(player.Allies[i]);
                foreach (int otherId in seen)
                {
                    byte otherByte = (byte)otherId;
                    NationState other = world.Nation(otherByte);
                    if (other == null) continue;
                    relations.Add(new Dictionary<string, object>
                    {
                        { "tag", other.Tag },
                        { "name", other.Name },
                        { "nameArabic", other.NameArabic },
                        { "provinces", counts[otherId] },
                        { "grievance", other.Grievances[player.Id] },
                        { "ourGrievance", player.Grievances[otherByte] },
                        { "atWar", player.IsAtWarWith(otherByte) },
                        { "ally", player.IsAlliedWith(otherByte) },
                        { "stability", other.Stability }
                    });
                }
            }

            Dictionary<string, object> payload = new Dictionary<string, object>
            {
                { "tick", world.Tick },
                { "date", ArabicText.DateAt(world.Tick) },
                { "isoDate", GameTime.FormatIso(GameTime.DateAt(world.Tick)) },
                { "year", GameTime.DateAt(world.Tick).Year },
                { "running", !world.Paused },
                { "paused", world.Paused },
                { "speed", world.Speed },
                { "owners", Convert.ToBase64String(owners) },
                { "controllers", Convert.ToBase64String(controllers) },
                { "armies", armies },
                { "bases", bases },
                { "foreignArmies", foreign },
                { "atWar", atWar },
                { "allies", allies },
                { "relations", relations },
                { "selection", SelectionPayload(world) },
                { "cheatsEnabled", world.CheatsEnabled },
                { "difficulty", world.DifficultyLevel },
                { "difficultyName", Difficulty.Name(world.DifficultyLevel) },
                { "cheats", CheatRows(world) },
                { "player", player == null ? null : new Dictionary<string, object>
                    {
                        { "tag", player.Tag },
                        { "name", player.Name },
                        { "nameArabic", player.NameArabic },
                        { "treasury", player.Treasury },
                        { "spyCost", EspionageSystem.MissionCost },
                        { "frontTiles", player.FrontTiles }, { "frontActive", player.FrontActive },
                        { "frontCovered", FrontSystem.Covered(world, player) },
                        { "manpower", player.Manpower },
                        { "provinces", counts[player.Id] },
                        { "stability", player.Stability },
                        { "exhaustion", player.WarExhaustion },
                        { "reputation", Math.Round(player.ReputationScore(), 2) },
                        { "defeated", player.IsDefeated },
                        { "food", player.Food },
                        { "water", player.Water },
                        { "goods", player.Goods },
                        { "weapons", player.Weapons },
                        { "autoBuild", player.AutoBuild },
                        { "autoArmy", player.AutoArmy },
                        { "autoBuildReserve", player.AutoBuildReserve },
                        // what changes each month, so the bar can write the change with its period
                        { "rates", Rates(player) },
                        { "government", (int)player.Government },
                        { "governmentName", GrandStrategy.Sim.World.Governments.NameOf(player.Government) },
                        { "governmentCost", GrandStrategy.Sim.World.Governments.ChangeCost },
                        { "governments", GovernmentChoices() },
                        { "ministers", MinisterRows(player) },
                        { "ministerCost", GrandStrategy.Sim.World.Ministries.AppointCost },
                        { "stateReligion", GrandStrategy.Sim.Map.ReligionSlot.NameArabic[player.StateReligion] },
                        { "alliance", AlliancePayload(world, player) },
                        { "nuclear", NuclearPayload(world, player) },
                        { "demand", DemandPayload(world, player) },
                        { "peaceOffer", PeaceOfferPayload(world, player) }
                    }
                },
                { "message", _lastMessage }
            };
            return payload;
        }

        /// <summary>The four posts with the numbers that matter: competence, loyalty, and what the post touches.</summary>
        private List<object> MinisterRows(NationState player)
        {
            List<object> rows = new List<object>();
            for (int i = 0; i < GrandStrategy.Sim.World.Ministries.Count; i++)
            {
                GrandStrategy.Sim.World.Minister minister = player.Ministers[i];
                rows.Add(new Dictionary<string, object>
                {
                    { "portfolio", i },
                    { "name", GrandStrategy.Sim.World.Ministries.NameOf(i) },
                    { "competence", minister == null ? 0 : (int)minister.Competence },
                    { "loyalty", minister == null ? 0 : (int)minister.Loyalty },
                    { "explain", GrandStrategy.Sim.World.Ministries.Explain((GrandStrategy.Sim.World.Portfolio)i) }
                });
            }
            return rows;
        }

        /// <summary>The forms a player can switch to, each with the line that says what it changes.</summary>
        private List<object> GovernmentChoices()
        {
            List<object> rows = new List<object>();
            for (int i = 0; i < GrandStrategy.Sim.World.Governments.Count; i++)
            {
                GrandStrategy.Sim.World.Government form = (GrandStrategy.Sim.World.Government)i;
                rows.Add(new Dictionary<string, object>
                {
                    { "kind", i },
                    { "name", GrandStrategy.Sim.World.Governments.NameOf(form) },
                    { "explain", GrandStrategy.Sim.World.Governments.Explain(form) }
                });
            }
            return rows;
        }

        private Dictionary<string, object> Rates(NationState player)
        {
            double income, upkeep;
            int manpower;
            GrandStrategy.Sim.Engine.EconomySystem.Projected(_sim, player.Id, out income, out upkeep, out manpower);
            return new Dictionary<string, object>
            {
                { "period", "monthly" },
                { "periodShort", "/mo" },
                { "treasury", (int)Math.Round(income - upkeep) },
                { "manpower", manpower }
            };
        }

        // ------------------------------------------------------------------ clock

        private Dictionary<string, object> Tick(int ticks)
        {
            if (_sim == null) return Error("no game running");
            if (ticks < 1) ticks = 1;
            if (ticks > 240) ticks = 240;
            _sim.World.Paused = false;
            int simulated = _sim.AdvanceTo(_sim.World.Tick + ticks, true);
            Dictionary<string, object> response = StateResponse();
            ((Dictionary<string, object>)response["state"])["simulated"] = simulated;
            return response;
        }

        private Dictionary<string, object> SetSpeed(int speed)
        {
            if (_sim == null) return Error("no game running");
            if (speed < 1) speed = 1;
            if (speed > 5) speed = 5;
            _sim.World.Speed = (byte)speed;
            return StateResponse();
        }

        private Dictionary<string, object> SetPaused(bool paused)
        {
            if (_sim == null) return Error("no game running");
            _sim.World.Paused = paused;
            return StateResponse();
        }

        // ------------------------------------------------------------------ commands

        private static bool Bool(Dictionary<string, object> args, string key)
        {
            if (args == null || !args.ContainsKey(key)) return false;
            object value = args[key];
            if (value is bool) return (bool)value;
            if (value is string) return string.Equals((string)value, "true", StringComparison.OrdinalIgnoreCase) || (string)value == "1";
            if (value is double) return (double)value != 0;
            return false;
        }

        private Dictionary<string, object> Command(CommandType type, int targetNation, int provinceId, int armyId = -1,
            int amount = 0, int textId = 0)
        {
            if (_sim == null) return Error("no game running");
            byte actor = _sim.World.PlayerNation;
            SimCommand command = new SimCommand(type, actor, _sim.World.Tick, (byte)Math.Max(0, targetNation), provinceId, armyId, amount, textId);
            CommandResult result = _sim.Apply(command);
            _lastMessage = result.Accepted ? "" : OutcomeText(result.Outcome);
            Dictionary<string, object> response = StateResponse();
            response["accepted"] = result.Accepted;
            response["outcome"] = result.Outcome.ToString();
            response["message"] = _lastMessage;
            return response;
        }

        /// <summary>The treasury the auto-builder will never spend below. Clamped to something a player can live
        /// with: the machine must not be able to leave an army unpaid.</summary>
        private Dictionary<string, object> SetReserve(int amount)
        {
            if (_sim == null) return Error("no game running");
            NationState player = _sim.World.Nation(_sim.World.PlayerNation);
            if (player == null) return Error("no player");
            player.AutoBuildReserve = Math.Max(0, Math.Min(2000, amount));
            Dictionary<string, object> response = StateResponse();
            response["accepted"] = true;
            response["message"] = "";
            return response;
        }

        private static string OutcomeText(CommandOutcome outcome)
        {
            switch (outcome)
            {
                case CommandOutcome.Accepted: return "";
                case CommandOutcome.RejectedInvalidActor: return "That order is not from your nation";
                case CommandOutcome.RejectedInvalidTarget: return "Target not found";
                case CommandOutcome.RejectedNotAllowed: return "That order is not allowed now";
                case CommandOutcome.RejectedNoSuchArmy: return "No army with that number";
                case CommandOutcome.RejectedNoSupply: return "The army cannot move: no supply";
                case CommandOutcome.RejectedInsufficientFunds: return "Treasury is short";
                case CommandOutcome.RejectedAtWar: return "You are already at war";
                case CommandOutcome.RejectedNotAtWar: return "You are not at war with them";
                default: return "The order was not carried out";
            }
        }

        // ------------------------------------------------------------------ panels

        /// <summary>The provinces held in a multi-selection, so the client can draw them as picked.</summary>
        private static List<object> SelectionPayload(WorldState world)
        {
            List<object> selection = new List<object>();
            for (int i = 0; i < world.SelectedProvinces.Count; i++) selection.Add(world.SelectedProvinces[i]);
            return selection;
        }


        /// <summary>The card a foreign province opens: who owns it, how the two countries stand, and every
        /// country-level move with its price, its effect, and the reason it is refused when it is refused.</summary>
        private Dictionary<string, object> CountryPanel(string tag)
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            int id = NationByTag(tag);
            NationState other = id < 0 ? null : world.Nation((byte)id);
            NationState player = world.Nation(world.PlayerNation);
            if (other == null || player == null) return Error("no such nation");

            int relation = world.Relation(player.Id, other.Id);
            bool atWar = player.IsAtWarWith(other.Id);
            bool allied = player.Allies.Contains(other.Id);
            int myProvinces = world.CountControlledBy(player.Id);
            int theirProvinces = world.CountControlledBy(other.Id);

            List<object> actions = new List<object>();
            actions.Add(ActionRow("relations", "حسّن العلاقات", "العلاقة +" + ArabicText.Digits(DiplomacySystem.ImproveRelationsGain),
                DiplomacySystem.ImproveRelationsCost, relation < 100,
                relation >= 100 ? "العلاقة في أقصاها" : null, player.Treasury >= DiplomacySystem.ImproveRelationsCost, DiplomacySystem.ImproveRelationsCost));
            actions.Add(ActionRow("propaganda", "دعاية ضدهم",
                "استقرارهم −" + ArabicText.Digits(DiplomacySystem.PropagandaStabilityLoss) + "، العلاقة −" + ArabicText.Digits(DiplomacySystem.PropagandaRelationLoss),
                DiplomacySystem.PropagandaCost, !atWar,
                atWar ? "إحنا في حرب معاهم" : null, player.Treasury >= DiplomacySystem.PropagandaCost, DiplomacySystem.PropagandaCost));
            actions.Add(ActionRow("tradepact", "اتفاق تجاري", "فتح التجارة بين البلدين", 40, !atWar,
                atWar ? "إحنا في حرب معاهم" : null, player.Treasury >= 40, 40));
            actions.Add(ActionRow("alliance", "حلف دفاعي", "يدخلوا معانا في حلف", 0, !atWar && !allied && relation >= 40,
                atWar ? "إحنا في حرب معاهم" : allied ? "إحنا حلفاء بالفعل" : relation < 40 ? "العلاقة أقل من 40" : null, true, 0));
            bool strongEnough = myProvinces >= theirProvinces * 2;
            actions.Add(ActionRow("demand", "اطلب ضم أو تبعية", "يتبعونا لو إحنا أقوى منهم", Subjects.DemandCost, !atWar && strongEnough,
                atWar ? "إحنا في حرب معاهم" : strongEnough ? null : "لازم ولاياتنا ضعف ولاياتهم",
                player.Treasury >= Subjects.DemandCost, Subjects.DemandCost));
            // the embassy we keep there, or the one we could open
            GrandStrategy.Sim.Diplomacy.Embassy embassy = GrandStrategy.Sim.Diplomacy.DiplomacySystem.Find(world, player.Id, other.Id);
            if (embassy != null)
                actions.Add(ActionRow("closeembassy", "اقفل السفارة", "العلاقة −" + ArabicText.Digits(DiplomacySystem.EmbassyClosingLoss), 0, true, null, true, 0));
            else
                actions.Add(ActionRow("embassy", "افتح سفارة", "العلاقة +" + ArabicText.Digits(DiplomacySystem.EmbassyOpeningGain) + "، وبعدها +" +
                    ArabicText.Digits(DiplomacySystem.EmbassyMonthlyDrift) + " كل شهر", DiplomacySystem.EmbassyCost,
                    !atWar && relation > -60, atWar ? "إحنا في حرب معاهم" : relation <= -60 ? "العلاقة متوترة أوي لسفارة" : null,
                    player.Treasury >= DiplomacySystem.EmbassyCost, DiplomacySystem.EmbassyCost));
            // a go-between we actually have an embassy in, on speaking terms with both of us
            NationState mediator = null;
            for (int m = 0; m < world.Embassies.Count; m++)
            {
                GrandStrategy.Sim.Diplomacy.Embassy post = world.Embassies[m];
                if (post.Owner != player.Id || post.Host == other.Id) continue;
                NationState candidate = world.Nation(post.Host);
                if (candidate == null || candidate.IsDefeated) continue;
                if (candidate.IsAtWarWith(other.Id) || player.IsAtWarWith(candidate.Id)) continue;
                if (world.Relation(candidate.Id, other.Id) < 0) continue;
                mediator = candidate;
                break;
            }
            actions.Add(ActionRow("mediate", "اطلب وساطة",
                mediator != null ? "وساطة " + (mediator.NameArabic ?? mediator.Name) + " · العلاقة +" + ArabicText.Digits(DiplomacySystem.MediationGain) : "محتاج سفارة في بلد تالت",
                DiplomacySystem.MediationCost, mediator != null,
                mediator == null ? "افتح سفارة في بلد تاني الأول" : null,
                player.Treasury >= DiplomacySystem.MediationCost, DiplomacySystem.MediationCost));
            // a base on their ground: the engine decides, and the card shows its answer before you pay
            int baseHere = other.CapitalProvince;
            bool baseFree = baseHere >= 0 && GrandStrategy.Sim.World.BaseSystem.At(world, baseHere) == null;
            bool baseWanted = baseFree && GrandStrategy.Sim.World.BaseSystem.AcceptsRequest(world, player.Id, other.Id);
            string baseWhy = atWar ? "إحنا في حرب معاهم"
                : !baseFree ? "فيه قاعدة على المحافظة دي بالفعل"
                : allied ? null
                : other.Overlord == player.Id ? null
                : "مش هيوافقوا: لازم حلف معاهم، أو تبعية، أو جيشنا ضعف جيشهم";
            actions.Add(ActionRow("requestbase", "اطلب قاعدة عسكرية", "قاعدة في عاصمتهم: تموين ومدى أطول",
                GrandStrategy.Sim.World.BaseSystem.RequestCost, baseWanted && !atWar, baseWhy,
                player.Treasury >= GrandStrategy.Sim.World.BaseSystem.RequestCost, GrandStrategy.Sim.World.BaseSystem.RequestCost));
            actions.Add(ActionRow("war", "أعلن الحرب", "حرب مفتوحة", 0, !atWar,
                atWar ? "إحنا في حرب معاهم" : null, true, 0));

            return new Dictionary<string, object>
            {
                { "ok", true },
                { "tag", other.Tag },
                { "name", other.Name },
                { "nameArabic", other.NameArabic ?? other.Name },
                { "relation", relation },
                { "relationLabel", RelationLabel(relation) },
                { "provinces", theirProvinces },
                { "mine", myProvinces },
                { "atWar", atWar },
                { "allied", allied },
                { "stability", (int)other.Stability },
                { "power", new Dictionary<string, object>
                    {
                        { "army", ArmyStrength(world, other.Id) },
                        { "treasury", other.Treasury },
                        { "allies", other.Allies.Count },
                        { "bloc", world.AllianceOf(other.Id) != null ? world.AllianceOf(other.Id).NameArabic : "" },
                        { "exhaustion", other.WarExhaustion },
                        { "provinces", theirProvinces }
                    } },
                { "stance", LastStance(world, player.Id, other.Id) },
                { "mediator", mediator != null ? mediator.Id : 0 },
                { "actions", actions },
                { "state", StatePayload() }
            };
        }

        /// <summary>The men a nation has under arms, in thousands: the first number a country card leads with.</summary>
        private static int ArmyStrength(WorldState world, byte nation)
        {
            int strength = 0;
            for (int i = 0; i < world.Armies.Count; i++)
                if (world.Armies[i].Nation == nation) strength += world.Armies[i].Strength;
            return strength;
        }

        /// <summary>The last thing that happened between the two of us, in the words the book uses, with its date.
        /// A card that cannot say what the two countries last did to each other is a card of numbers only.</summary>
        private static Dictionary<string, object> LastStance(WorldState world, byte mine, byte theirs)
        {
            Dictionary<string, object> stance = new Dictionary<string, object>();
            List<GrandStrategy.Sim.Events.SimEvent> events = world.Events.Between(Math.Max(0, world.Tick - 24L * 30L * 24L), world.Tick);
            for (int i = events.Count - 1; i >= 0; i--)
            {
                GrandStrategy.Sim.Events.SimEvent evt = events[i];
                bool between = (evt.Actor == theirs && evt.Target == mine) || (evt.Actor == mine && evt.Target == theirs);
                if (!between) continue;
                string text = GrandStrategy.Sim.Narrative.EventProse.Line(world, evt);
                if (text == null) continue;
                stance["text"] = text;
                stance["when"] = GrandStrategy.Sim.Narrative.ArabicText.DateAt(evt.Tick);
                stance["type"] = evt.Type.ToString();
                return stance;
            }
            stance["text"] = "";
            stance["when"] = "";
            stance["type"] = "";
            return stance;
        }

        /// <summary>One country-level action, with the words the card shows and the reason it is greyed out.</summary>
        private static Dictionary<string, object> ActionRow(string verb, string label, string effect, int cost,
            bool enabled, string reason, bool affordable, int price)
        {
            string why = reason;
            if (why == null && !affordable) why = "الخزانة مش مكفية: محتاج " + ArabicText.Digits(price);
            return new Dictionary<string, object>
            {
                { "verb", verb },
                { "label", label },
                { "effect", effect },
                { "cost", cost },
                { "enabled", enabled && affordable },
                { "reason", why ?? "" }
            };
        }

        /// <summary>Supply in words: whether a line reaches this province, how far it ran, and what a base does here.
        /// It rides on the line that used to carry a bare level number, so the card does not grow a row and scroll.</summary>
        private string SupplyWords(WorldState world, int provinceId, int level)
        {
            int reach = provinceId >= 0 && provinceId < world.SupplyDistance.Length ? world.SupplyDistance[provinceId] : -1;
            string text;
            if (reach < 0) text = "الإمداد مقطوع";
            else if (reach == 0) text = "الإمداد من هنا";
            else text = "الإمداد من " + ArabicText.Digits(reach) + " ولاية";
            // what the level is worth: the same factor a battle multiplies an army's strength by
            text += " · التموين " + ArabicText.Digits(level) + "/100 · قوة القتال " +
                    ArabicText.Digits((int)Math.Round(GrandStrategy.Sim.Military.CombatSystem.SupplyFactor(level) * 100)) + "%";
            MilitaryBase site = BaseSystem.At(world, provinceId);
            if (site != null) text += " · " + BaseRangeWords(site);
            return text;
        }

        /// <summary>The three base kinds in the language the card is written in.</summary>
        private static string BaseKindArabic(byte kind)
        {
            if (kind == BaseKind.Naval) return "قاعدة بحرية";
            if (kind == BaseKind.Air) return "قاعدة جوية";
            return "قاعدة عسكرية";
        }

        /// <summary>
        /// What a base actually does around it, in the engine's own terms: a naval base covers sea lanes, an air
        /// base lifts the owner's armies for a few hops, an army base is a supply source where it stands. Every
        /// number here is a constant or a walk the simulation itself uses, never a figure typed into the page.
        /// </summary>
        private string BaseRangeWords(MilitaryBase site)
        {
            string name = BaseKindArabic(site.Kind);
            if (site.Kind == BaseKind.Naval)
            {
                int lanes = ReachOf(site).Count;
                return lanes > 0
                    ? name + " بتمدّي " + ArabicText.Digits(lanes) + " ولاية بحرية"
                    : name + " على الشط، ومفيش خطوط بحرية مفتوحة منه";
            }
            if (site.Kind == BaseKind.Air)
                return name + " بيدي +" + ArabicText.Digits(BaseSystem.AirSupportPercent) + "% قتال لجيوشك لحد " +
                       ArabicText.Digits(BaseSystem.AirSupportHops) + " ولاية";
            return name + " مصدر إمداد للولاية اللي هو فيها";
        }

        /// <summary>
        /// The supply facts of one province, so the card can lay them out instead of reading a sentence:
        /// where the line comes from, what the level is worth in a fight, and how far the base here reaches.
        /// </summary>
        private Dictionary<string, object> SupplyPayload(WorldState world, int provinceId)
        {
            ProvinceState province = world.Province(provinceId);
            int distance = provinceId >= 0 && provinceId < world.SupplyDistance.Length ? world.SupplyDistance[provinceId] : -1;
            int level = province != null ? province.SupplyLevel : 0;
            MilitaryBase site = BaseSystem.At(world, provinceId);
            Dictionary<string, object> baseInfo = null;
            if (site != null)
            {
                List<int> lanes = ReachOf(site);
                baseInfo = new Dictionary<string, object>
                {
                    { "kindName", BaseKind.Name(site.Kind) },
                    { "reachCount", lanes.Count },
                    { "rangeWords", BaseRangeWords(site) }
                };
            }
            return new Dictionary<string, object>
            {
                { "level", level },
                { "distance", distance },
                { "connected", distance >= 0 },
                { "combatPercent", (int)Math.Round(GrandStrategy.Sim.Military.CombatSystem.SupplyFactor(level) * 100) },
                { "words", SupplyWords(world, provinceId, level) },
                { "baseWords", site != null ? BaseRangeWords(site) : "" },
                { "base", baseInfo }
            };
        }

        private static string RelationLabel(int relation)
        {
            if (relation <= -60) return "حرب باردة";
            if (relation <= -20) return "متوترة";
            if (relation < 20) return "عادية";
            if (relation < 60) return "ودّية";
            return "تحالف قوي";
        }

        private Dictionary<string, object> ProvincePanel(int provinceId)
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            ProvinceState province = world.Province(provinceId);
            if (province == null) return Error("no such province");
            world.SelectedProvince = provinceId;

            ProvinceDefinition geo = _map.Provinces[provinceId];
            NationState owner = world.Nation(province.Owner);
            NationState controller = world.Nation(province.Controller);
            NationState player = world.Nation(world.PlayerNation);

            List<object> panelReligion = new List<object>();
            List<object> lines = new List<object>
            {
                "Owner: " + (owner != null ? owner.Name : "Neutral"),
                "Control: " + (controller != null ? controller.Name : "Neutral"),
                "Population " + ArabicText.Digits(province.Population) + " k" + "   ·   " + "Wealth " + ArabicText.Digits(province.Wealth),
                "التحصين " + ArabicText.Digits(province.Fortification) + "/10" + "   ·   " + SupplyWords(world, provinceId, province.SupplyLevel),
                "Unrest " + ArabicText.Digits(province.Unrest) + "/100"
            };
            // population growth, and the one thing driving it this month
            lines.Add("Population growth " + (province.GrowthPermille >= 0 ? "+" : "−") +
                      ArabicText.Digits(Math.Abs(province.GrowthPermille) / 10) + "." + ArabicText.Digits(Math.Abs(province.GrowthPermille) % 10) +
                      "% monthly · " + GrandStrategy.Sim.Economy.GrowthReason.LabelEn(province.GrowthReason));
            if (province.Building != 0 || province.BuildProgress > 0)
                lines.Add("Building " + Buildings.NameOf((BuildingKind)province.Building) +
                          (province.BuildProgress > 0 ? " · " + ArabicText.Digits(province.BuildProgress) + "%" : ""));
            lines.Add("Food " + ArabicText.Digits(province.Food) + " · Water " + ArabicText.Digits(province.Water) +
                      " · Goods " + ArabicText.Digits(province.Goods) + " · Weapons " + ArabicText.Digits(province.Weapons));
            if (province.IsOccupied && controller != null)
                lines.Add("Occupied by " + controller.Name + (owner != null ? " instead of " + owner.Name : ""));
            if (province.IsOccupied)
            {
                bool garrison = false;
                List<Army> garrisonArmies = world.ArmiesIn(province.Id);
                for (int a = 0; a < garrisonArmies.Count; a++)
                    if (garrisonArmies[a].Nation == province.Controller && garrisonArmies[a].Strength > 0) { garrison = true; break; }
                lines.Add("المقاومة " + ArabicText.Digits(province.Resistance) + "/100 · " +
                    (garrison ? "فيه جيش بيقعد فيها فالمقاومة بتنزل"
                              : (province.Resistance >= 60 ? "قريبة تقوم وتخرج المحتل" : "محتاجة جيش يقعد فيها")));
            }
            if (province.ClaimedBy != GrandStrategy.Sim.Diplomacy.Claims.None)
            {
                NationState claimer = world.Nation(province.ClaimedBy);
                if (claimer != null) lines.Add("مطالبة: " + claimer.NameArabic + " بيقول إن المحافظة بتاعته");
            }
            // the faith the province actually holds, and whether it is the ruler's own faith
            int religionTotal = GrandStrategy.Sim.Engine.ReligionSystem.Total(province);
            if (religionTotal > 0)
            {
                List<object> faiths = new List<object>();
                for (int slot = 0; slot < province.Religion.Length; slot++)
                {
                    if (province.Religion[slot] <= 0) continue;
                    faiths.Add(new Dictionary<string, object>
                    {
                        { "slot", slot },
                        { "name", GrandStrategy.Sim.Map.ReligionSlot.NameArabic[slot] },
                        { "percent", province.Religion[slot] }
                    });
                }
                // the ruler's faith is only worth saying when it is not the province's own: that is the friction
                int dominant = GrandStrategy.Sim.Engine.ReligionSystem.Dominant(province);
                string rulerNote = controller != null && dominant >= 0 && dominant != controller.StateReligion
                    ? " · ruled by " + GrandStrategy.Sim.Map.ReligionSlot.NameArabic[controller.StateReligion]
                    : "";
                // the shares are the country's published mix spread over its provinces, not a provincial census
                lines.Add("Religion (estimate): " + ReligionLine(province, religionTotal) + rulerNote);
                panelReligion = faiths;
            }

            Dictionary<string, object> supplyBlock = SupplyPayload(world, provinceId);
            List<Army> here = world.ArmiesIn(provinceId);
            if (here.Count > 0)
            {
                for (int i = 0; i < here.Count; i++)
                {
                    NationState armyOwner = world.Nation(here[i].Nation);
                    lines.Add("Army " + (armyOwner != null ? armyOwner.Name : "?") + ": " +
                              ArabicText.Digits(here[i].Strength) + " k · Morale " + ArabicText.Digits(here[i].Morale));
                }
            }

            List<object> build = new List<object>();
            bool canBuildHere = player != null && province.Controller == player.Id;
            bool busy = province.Building != 0 && province.BuildProgress < 100;
            for (int b = 0; b < Buildings.All.Length; b++)
            {
                BuildingSpec spec = Buildings.All[b];
                bool coastOk = !spec.NeedsCoast || geo.IsCoastal;
                bool bigEnough = spec.NeedsPopulation <= 0 || province.Population >= spec.NeedsPopulation;
                bool built = province.Building == (byte)spec.Kind;
                bool affordable = player != null && player.Treasury >= spec.Cost;
                string hint;
                if (!canBuildHere) hint = "Province is not yours";
                else if (busy) hint = "Construction is running here";
                else if (!coastOk) hint = "Landlocked province";
                else if (!bigEnough) hint = "Population too small: needs " + ArabicText.Digits(spec.NeedsPopulation) + " k";
                else if (built) hint = "Already built";
                else if (!affordable) hint = "Treasury is short: needs " + ArabicText.Digits(spec.Cost);
                else hint = "Finishes in " + ArabicText.Digits(spec.Months) + " months";
                build.Add(new Dictionary<string, object>
                {
                    { "kind", (int)spec.Kind },
                    { "label", spec.NameArabic ?? spec.NameEn },
                    { "labelEnglish", spec.NameEn },
                    { "cost", spec.Cost },
                    { "months", spec.Months },
                    { "effect", EffectText(spec) },
                    { "category", (int)spec.Category },
                    { "categoryName", Buildings.CategoryName(spec.Category) },
                    { "built", built },
                    { "progress", built ? province.BuildProgress : 0 },
                    { "enabled", canBuildHere && !busy && coastOk && bigEnough && !built && affordable }
                });
                ((Dictionary<string, object>)build[build.Count - 1])["hint"] = hint;
            }
            build.Add(new Dictionary<string, object>
            {
                { "kind", -1 },
                { "label", "التحصين" },
                { "cost", 30 },
                { "months", 0 },
                { "effect", "التحصين +1" },
                { "category", (int)BuildingCategory.Civic },
                { "categoryName", "خدمات" },
                { "built", false },
                { "progress", 0 },
                { "enabled", canBuildHere && province.Fortification < 10 && player != null && player.Treasury >= 30 },
                { "hint", province.Fortification >= 10 ? "Maximum fortification" : (canBuildHere ? "Instant" : "Province is not yours") }
            });

            List<object> actions = new List<object>();
            bool mine = player != null && province.Owner == player.Id;
            if (player != null && province.Controller != player.Id && province.Owner != player.Id)
            {
                string claimReason;
                bool canClaim = GrandStrategy.Sim.Diplomacy.Claims.CanClaim(_sim, player, province, out claimReason);
                actions.Add(Action("claim", "طالب بالمحافظة", canClaim, canClaim
                    ? "بتعلن إن المحافظة بتاعتك: احتلالها بيغضب أقل والحرب عليها مبرَّرة"
                    : claimReason));
            }
            bool enemy = player != null && owner != null && owner.Id != player.Id && player.IsAtWarWith(owner.Id);
            actions.Add(Action("recruit", "Recruit army", mine, mine ? "A new army in the province" : "Province is not yours"));
            if (player != null && enemy)
            {
                bool canCede = province.Owner == player.Id && province.Controller == player.Id && !province.IsCapital;
                actions.Add(Action("peacecede", "Cede the province for peace", canCede,
                    canCede ? "You hand the province to the enemy and stop the war" : "Not your province, or this is the capital"));
            }
            if (player != null)
            {
                bool strikeOk = player.HasWarhead && enemy;
                string strikeHint;
                if (!player.HasWarhead) strikeHint = "No warhead ready";
                else if (!enemy) strikeHint = "Not at war with them";
                else strikeHint = "It wipes the buildings, halves the population and costs you reputation";
                actions.Add(Action("nukestrike", "Nuclear strike", strikeOk, strikeHint));
            }
            if (owner != null && player != null && owner.Id != player.Id)
            {
                actions.Add(Action("war", "Declare war", !player.IsAtWarWith(owner.Id), owner.Name));
                actions.Add(Action("peace", "Offer peace", player.IsAtWarWith(owner.Id), owner.Name));
                actions.Add(Action("alliance", "Alliance", !player.IsAlliedWith(owner.Id), owner.Name));
                actions.Add(Action("spy", "Spies", true, ArabicText.Digits(EspionageSystem.MissionCost) + " from the treasury"));
                bool sanctioned = GrandStrategy.Sim.Economy.TradeSystem.IsSanctionedBy(_sim.World, owner.Id, player.Id);
                actions.Add(Action(sanctioned ? "liftsanction" : "sanction", sanctioned ? "Lift the sanctions" : "Impose sanctions", true,
                    sanctioned ? "Trade goes back to normal" : "A fifth of their income, and a twentieth of yours"));
                long breachTick;
                bool caseOpen = GrandStrategy.Sim.Diplomacy.InternationalCourt.HasOpenCase(_sim.World, player.Id, owner.Id, out breachTick);
                actions.Add(Action("courtcase", "Take it to the international court", caseOpen,
                    caseOpen ? "A tenth of their treasury, and the record shows the breach" : "They have not broken a treaty against you"));
                bool pact = GrandStrategy.Sim.Economy.TradeSystem.HasPact(_sim.World, player.Id, owner.Id);
                actions.Add(Action("tradepact", pact ? "Trade pact signed" : "Sign a trade pact", !pact && !player.IsAtWarWith(owner.Id),
                    pact ? "Already in force" : (player.IsAtWarWith(owner.Id) ? "Not while at war" : "A twentieth more income for both")));
                int arsenal = GrandStrategy.Sim.Military.Missiles.Count(_sim.World, player.Id);
                bool canStrike = arsenal > 0 && enemy;
                string missileHint;
                if (arsenal <= 0) missileHint = "No missile in the arsenal";
                else if (!enemy) missileHint = "Not at war with them";
                else missileHint = "One missile: unrest, casualties, and a reputation cost";
                actions.Add(Action("missile", "Missile strike", canStrike, missileHint));
            }
            if (enemy && player != null && player.ArmyIds.Count > 0)
                actions.Add(Action("move", "Move army", true, "Pick an army on the map first"));
            if (player != null)
            {
                MilitaryBase standing = BaseSystem.At(_sim.World, province.Id);
                string baseHint;
                if (standing != null) baseHint = standing.Name + " · " + BaseKind.Name(standing.Kind);
                else if (BaseSystem.CanBuildOn(_sim.World, player.Id, province.Id))
                    baseHint = "Build one here for " + ArabicText.Digits(BaseSystem.BuildCost);
                else baseHint = "Ask " + (owner != null ? owner.Name : "the owner") + " for ground";
                actions.Add(Action("base", "Base", true, baseHint));
            }

            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "province" },
                { "panel", new Dictionary<string, object>
                    {
                        { "province", provinceId },
                        { "title", province.Name },
                        { "ownerTag", owner != null ? owner.Tag : "" },
                        { "ownerName", owner != null ? owner.Name : "Neutral" },
                        { "controllerTag", controller != null ? controller.Tag : "" },
                        { "building", Buildings.NameOf((BuildingKind)province.Building) },
                        { "buildingKind", province.Building },
                        { "buildProgress", province.BuildProgress },
                        { "food", province.Food },
                        { "water", province.Water },
                        { "goods", province.Goods },
                        { "weapons", province.Weapons },
                        { "grievance", owner != null && player != null ? owner.Grievances[player.Id] : (byte)0 },
                        { "unrest", province.Unrest },
                        { "population", province.Population },
                        { "wealth", province.Wealth },
                        { "supply", province.SupplyLevel },
                        { "supplyInfo", supplyBlock },
                        { "fortification", province.Fortification },
                        { "religion", panelReligion },
                        { "religionPressure", controller == null ? 0 : GrandStrategy.Sim.Engine.ReligionSystem.Pressure(province, controller.StateReligion) },
                        { "lines", lines },
                        { "build", build },
                        { "selectionCount", world.SelectedProvinces.Count },
                        { "inSelection", world.SelectedProvinces.Contains(provinceId) },
                        { "actions", actions },
                        { "memory", MemoryLines(provinceId) }
                    }
                }
            };
        }

        /// <summary>Everything the move bar shows before an order is given, and every number in it is the engine's:
        /// the path is the engine's own route, the hours are its ticks per province, the ground is the map's
        /// coordinates and the roads are the buildings standing on the way. Nothing here is invented, and nothing
        /// the engine cannot answer (fuel) is filled in.</summary>
        private Dictionary<string, object> MovePreview(int armyId, int provinceId)
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            Army army = world.ArmyById(armyId);
            if (army == null) return Error("no such army");
            NationState owner = world.Nation(army.Nation);
            ProvinceState from = army.ProvinceId >= 0 ? world.Provinces[army.ProvinceId] : null;
            ProvinceState to = provinceId >= 0 && provinceId < world.Provinces.Length ? world.Provinces[provinceId] : null;

            int ticksPerProvince = Math.Max(1, _sim.Config.BaseMoveTicksPerProvince);
            // the route the engine would actually walk: hop by hop, on a copy of the world so nothing moves
            List<int> path = new List<int>();
            int cursor = army.ProvinceId;
            bool found = false;
            for (int guard = 0; guard < 400; guard++)
            {
                int hop = MovementSystem.NextHopToward(_sim, army.Nation, cursor, provinceId, 4000);
                if (hop < 0) break;
                path.Add(hop);
                cursor = hop;
                if (hop == provinceId) { found = true; break; }
            }

            double km = 0;
            if (from != null && to != null && found)
            {
                int previous = army.ProvinceId;
                for (int i = 0; i < path.Count; i++)
                {
                    km += DistanceKm(_map.Provinces[previous], _map.Provinces[path[i]]);
                    previous = path[i];
                }
            }

            List<object> stops = new List<object>();
            for (int i = 0; i < path.Count; i++)
            {
                ProvinceState stop = world.Provinces[path[i]];
                stops.Add(new Dictionary<string, object>
                {
                    { "id", path[i] },
                    { "name", stop.Name },
                    { "lon", _map.Provinces[path[i]].CenterLon },
                    { "lat", _map.Provinces[path[i]].CenterLat },
                    { "building", Buildings.NameOf((BuildingKind)stop.Building) },
                    { "roads", Buildings.MovementBonus(stop.Building) > 0 }
                });
            }

            int hours = path.Count * ticksPerProvince;
            double unitLon, unitLat;
            bool unitHasPos = GrandStrategy.Sim.Military.MovementSystem.PositionOf(_sim, army, out unitLon, out unitLat);
            Dictionary<string, object> unit = new Dictionary<string, object>
            {
                { "lon", unitHasPos ? Math.Round(unitLon, 4) : 0.0 },
                { "lat", unitHasPos ? Math.Round(unitLat, 4) : 0.0 },
                { "id", army.Id },
                { "tag", owner != null ? owner.Tag : "" },
                { "name", owner != null ? owner.Name : "Army" },
                { "nameArabic", owner != null ? owner.NameArabic : "" },
                { "strength", army.Strength },
                { "morale", army.Morale },
                { "supply", army.Supply },
                { "tanks", army.Tanks },
                { "planes", army.Planes },
                // the words are written here, where the numbers are: a sentence assembled in the page from Arabic
                // and English pieces came out half translated
                { "equipmentArabic", EquipmentArabic(army) },
                { "typeArabic", ArmyTypeArabic(army) },
                { "stance", (int)army.Stance },
                { "stanceArabic", GrandStrategy.Sim.Military.StanceSystem.NameArabic(army.Stance) },
                { "useRoads", army.UseRoads },
                { "moving", army.IsMoving },
                { "progress", army.MoveProgress },
                { "fuel", army.Fuel },
                { "fastPace", army.FastPace },
                { "fuelCapacity", Army.FuelCapacity },
                { "fuelPerProvince", _sim.Config.FuelPerProvince },
                { "ticksPerProvince", ticksPerProvince }
            };
            Dictionary<string, object> target = to == null ? null : new Dictionary<string, object>
            {
                { "id", provinceId },
                { "name", to.Name },
                { "lon", _map.Provinces[provinceId].CenterLon },
                { "lat", _map.Provinces[provinceId].CenterLat },
                { "owner", world.Nation(to.Owner) != null ? world.Nation(to.Owner).Name : "Neutral" }
            };
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "movepreview" },
                { "unit", unit }, { "destination", target },
                { "reachable", found },
                { "reason", found ? "" : (to == null ? "no destination" : "no route to " + to.Name) },
                { "route", stops },
                { "hops", path.Count },
                { "km", Math.Round(km, 1) },
                { "hours", hours },
                { "days", Math.Round(hours / 24.0, 1) }
            };
        }

        /// <summary>
        /// The four factions as the country card shows them: how each one feels, how much weight it carries, what
        /// the government did to it lately, and whether it is close enough to turning that the player should care.
        /// </summary>
        private Dictionary<string, object> FactionsPanel()
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            if (player == null) return Error("no player nation");
            GrandStrategy.Sim.Politics.FactionSystem.Recompute(_sim, player);

            List<object> rows = new List<object>();
            for (int f = 0; f < GrandStrategy.Sim.Politics.FactionSystem.Count; f++)
            {
                GrandStrategy.Sim.Politics.Faction faction = (GrandStrategy.Sim.Politics.Faction)f;
                int mood = player.FactionMood[f];
                int influence = player.FactionInfluence[f];
                string state;
                if (mood >= 70) state = "راضية";
                else if (mood >= 45) state = "متضايقة شوية";
                else if (mood >= GrandStrategy.Sim.Politics.FactionSystem.RevoltMood) state = "غاضبة";
                else state = influence >= GrandStrategy.Sim.Politics.FactionSystem.RevoltInfluence ? "على وش انقلاب" : "غاضبة بس ضعيفة";
                rows.Add(new Dictionary<string, object>
                {
                    { "faction", f },
                    { "name", GrandStrategy.Sim.Politics.FactionSystem.NameArabic(faction) },
                    { "nameEnglish", GrandStrategy.Sim.Politics.FactionSystem.NameEnglish(faction) },
                    { "mood", mood },
                    { "influence", influence },
                    { "state", state },
                    { "stateEnglish", mood >= 70 ? "Pleased" : mood >= 45 ? "Uneasy" :
                        mood >= GrandStrategy.Sim.Politics.FactionSystem.RevoltMood ? "Angry" :
                        influence >= GrandStrategy.Sim.Politics.FactionSystem.RevoltInfluence ? "At risk of revolt" : "Angry but weak" },
                    { "danger", mood < GrandStrategy.Sim.Politics.FactionSystem.RevoltMood &&
                                influence >= GrandStrategy.Sim.Politics.FactionSystem.RevoltInfluence }
                });
            }
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "factions" },
                { "rows", rows },
                { "drift", GrandStrategy.Sim.Politics.FactionSystem.StabilityDrift(player) },
                { "stability", player.Stability },
                { "revoltMood", GrandStrategy.Sim.Politics.FactionSystem.RevoltMood },
                { "revoltInfluence", GrandStrategy.Sim.Politics.FactionSystem.RevoltInfluence }
            };
        }

        /// <summary>
        /// The hybrid war in one place: what each arm costs, what it does to the target, and the nations you can
        /// point it at. Costs and effects are the engine's constants, so the row can never promise more than the
        /// command delivers.
        /// </summary>
        private Dictionary<string, object> CovertPanel(string tag)
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            if (player == null) return Error("no player nation");

            List<object> targets = new List<object>();
            NationState chosen = null;
            for (int n = 1; n < world.Nations.Length; n++)
            {
                NationState other = world.Nations[n];
                if (other == null || other.Id == player.Id) continue;
                if (!other.IsAtWarWith(player.Id) && player.Grievances[other.Id] < 40) continue;
                targets.Add(new Dictionary<string, object>
                {
                    { "tag", other.Tag }, { "name", other.NameArabic }, { "nameEnglish", other.Name }, { "atWar", other.IsAtWarWith(player.Id) }
                });
                if (chosen == null) chosen = other;
                if (!string.IsNullOrEmpty(tag) && other.Tag == tag) chosen = other;
            }
            if (chosen == null) return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "covert" }, { "targets", targets }, { "rows", new List<object>() },
                { "note", "مفيش دولة في حرب معاك ولا في خلاف كبير، فمفيش هدف للحرب الخفية" }
            };

            List<object> rows = new List<object>();
            rows.Add(CovertRow("spy", "عملاء", "Agents", EspionageSystem.MissionCost,
                "بيحاولوا يثيروا اضطرابات", "Try to stir unrest", player.Treasury >= EspionageSystem.MissionCost));
            rows.Add(CovertRow("propaganda", "دعاية", "Propaganda", GrandStrategy.Sim.Diplomacy.DiplomacySystem.PropagandaCost,
                "استقرار العدو −" + ArabicText.Digits(GrandStrategy.Sim.Diplomacy.DiplomacySystem.PropagandaStabilityLoss) +
                " والعلاقة −" + ArabicText.Digits(GrandStrategy.Sim.Diplomacy.DiplomacySystem.PropagandaRelationLoss),
                "Lowers stability and relations", !player.IsAtWarWith(chosen.Id) && player.Treasury >= GrandStrategy.Sim.Diplomacy.DiplomacySystem.PropagandaCost));
            rows.Add(CovertRow("cyber-treasury", "سايبر: الخزينة", "Cyber: Treasury", GrandStrategy.Sim.Diplomacy.CyberSystem.Cost,
                "بتاخد لحد " + ArabicText.Digits(GrandStrategy.Sim.Diplomacy.CyberSystem.TreasurySteal) + " من خزينة العدو", "Steal up to " + CyberSystem.TreasurySteal,
                player.Treasury >= GrandStrategy.Sim.Diplomacy.CyberSystem.Cost));
            rows.Add(CovertRow("cyber-stability", "سايبر: الاستقرار", "Cyber: Stability", GrandStrategy.Sim.Diplomacy.CyberSystem.Cost,
                "استقرار العدو −" + ArabicText.Digits(GrandStrategy.Sim.Diplomacy.CyberSystem.StabilityHit), "Lower stability by up to " + CyberSystem.StabilityHit,
                player.Treasury >= GrandStrategy.Sim.Diplomacy.CyberSystem.Cost));
            rows.Add(CovertRow("cyber-exhaustion", "سايبر: إنهاك الحرب", "Cyber: War exhaustion", GrandStrategy.Sim.Diplomacy.CyberSystem.Cost,
                "إنهاك حرب العدو +" + ArabicText.Digits(GrandStrategy.Sim.Diplomacy.CyberSystem.ExhaustionHit), "Raise exhaustion by up to " + CyberSystem.ExhaustionHit,
                player.Treasury >= GrandStrategy.Sim.Diplomacy.CyberSystem.Cost));

            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "covert" },
                { "targets", targets },
                { "target", chosen.Tag },
                { "targetName", chosen.NameArabic },
                { "treasury", player.Treasury },
                { "rows", rows }
            };
        }

        private static Dictionary<string, object> CovertRow(string id, string label, string labelEnglish, int cost, string effect, string effectEnglish, bool affordable)
        {
            return new Dictionary<string, object>
            {
                { "id", id }, { "label", label }, { "labelEnglish", labelEnglish }, { "cost", cost }, { "effect", effect }, { "effectEnglish", effectEnglish }, { "enabled", affordable }
            };
        }

        /// <summary>What the army carries, in words: tanks and aircraft by name, or a plain "none".</summary>
        private static string EquipmentArabic(Army army)
        {
            if (army.Tanks <= 0 && army.Planes <= 0) return "مفيش";
            string text = "";
            if (army.Tanks > 0) text += "دبابات " + ArabicText.Digits(army.Tanks);
            if (army.Planes > 0) text += (text.Length > 0 ? " · " : "") + "طائرات " + ArabicText.Digits(army.Planes);
            return text;
        }

        /// <summary>The kind of formation, read from what it actually carries.</summary>
        private static string ArmyTypeArabic(Army army)
        {
            if (army.Tanks > 0 && army.Planes > 0) return "مدرعة وجوية";
            if (army.Tanks > 0) return "مدرعة";
            if (army.Planes > 0) return "جوية";
            return "مشاة";
        }

        /// <summary>Great-circle distance between two province centres, in kilometres.</summary>
        private static double DistanceKm(GrandStrategy.Sim.Map.ProvinceDefinition a, GrandStrategy.Sim.Map.ProvinceDefinition b)
        {
            double lat1 = a.CenterLat * Math.PI / 180.0, lat2 = b.CenterLat * Math.PI / 180.0;
            double dLat = lat2 - lat1, dLon = (b.CenterLon - a.CenterLon) * Math.PI / 180.0;
            double h = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) + Math.Cos(lat1) * Math.Cos(lat2) * Math.Sin(dLon / 2) * Math.Sin(dLon / 2);
            return 6371.0 * 2 * Math.Asin(Math.Min(1, Math.Sqrt(h)));
        }

        private Dictionary<string, object> ArmyPanel(int armyId)
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            Army army = world.ArmyById(armyId);
            if (army == null) return Error("no such army");
            NationState owner = world.Nation(army.Nation);
            ProvinceDefinition at = army.ProvinceId >= 0 ? _map.Provinces[army.ProvinceId] : null;
            List<object> lines = new List<object>
            {
                "Strength " + ArabicText.Digits(army.Strength) + " k",
                "Tanks " + ArabicText.Digits(army.Tanks) + " · Planes " + ArabicText.Digits(army.Planes) +
                    " · Strength multiplier ×" + army.EquipmentMultiplier.ToString("0.0#", System.Globalization.CultureInfo.InvariantCulture),
                "Morale " + ArabicText.Digits(army.Morale) + "/100" + "   ·   " + "Supply " + ArabicText.Digits(army.Supply) + "/100" +
                    "   ·   " + "الوقود " + ArabicText.Digits(army.Fuel) + "/" + ArabicText.Digits(Army.FuelCapacity),
                "At " + (at != null ? (at.Name ?? at.Name) : "?"),
                army.IsMoving && army.MoveTarget >= 0 && _map.Provinces[army.MoveTarget] != null
                    ? "Moving to " + (_map.Provinces[army.MoveTarget].Name ?? _map.Provinces[army.MoveTarget].Name) + " · " + ArabicText.Digits(army.MoveProgress) + "%"
                    : "Standing still"
            };
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "army" },
                { "panel", new Dictionary<string, object>
                    {
                        { "army", army.Id },
                        { "title", "Army " + (owner != null ? owner.Name : "") },
                        { "ownerTag", owner != null ? owner.Tag : "" },
                        { "lines", lines },
                        { "mine", army.Nation == world.PlayerNation },
                    { "equipmentArabic", EquipmentArabic(army) },
                    { "typeArabic", ArmyTypeArabic(army) },
                        { "actions", ArmyActions(world, army) }
                    }
                }
            };
        }

        private List<object> ArmyActions(WorldState world, Army army)
        {
            NationState player = world.Nation(world.PlayerNation);
            bool mine = player != null && army.Nation == player.Id;
            List<object> actions = new List<object>();
            List<Army> here = world.ArmiesIn(army.ProvinceId);
            Army other = null;
            for (int i = 0; i < here.Count; i++)
                if (here[i].Id != army.Id && here[i].Nation == army.Nation) { other = here[i]; break; }
            actions.Add(Action("merge", "Merge with the other army", mine && other != null,
                other == null ? "No other army here" : "It adds its strength to your army"));
            actions.Add(Action("disband", "Disband army", mine, mine ? "The men return to the population" : "Not your army"));
            if (player != null)
            {
                bool industry = Armament.HasMilitaryIndustry(world, player.Id);
                bool tankFull = army.Tanks >= Armament.MaxTanks;
                bool planeFull = army.Planes >= Armament.MaxPlanes;
                string tankHint = !mine ? "Not your army"
                    : (!industry ? "Needs a military factory in one of your provinces"
                    : (tankFull ? "Maximum tanks in one army"
                    : (player.Treasury < Armament.TankCost ? "Treasury is short: needs " + ArabicText.Digits(Armament.TankCost)
                    : Armament.Explain(true))));
                string planeHint = !mine ? "Not your army"
                    : (!industry ? "Needs a military factory in one of your provinces"
                    : (planeFull ? "Maximum planes in one army"
                    : (player.Treasury < Armament.PlaneCost ? "Treasury is short: needs " + ArabicText.Digits(Armament.PlaneCost)
                    : Armament.Explain(false))));
                actions.Add(Action("tanks", "Buy a tank", mine && industry && !tankFull && player.Treasury >= Armament.TankCost, tankHint));
                actions.Add(Action("planes", "Buy a plane", mine && industry && !planeFull && player.Treasury >= Armament.PlaneCost, planeHint));
            }
            if (other != null)
                ((Dictionary<string, object>)actions[0])["into"] = other.Id;
            return actions;
        }

        /// <summary>The diplomacy sheet: one row per nation the player can act on, with the relations numbers and
        /// the actions that are legal right now. A control that cannot be used carries its reason.</summary>
        private Dictionary<string, object> DiplomacyPanel()
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            if (player == null) return Error("no player");
            List<object> rows = new List<object>();
            HashSet<int> seen = new HashSet<int>();
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Owner != player.Id) continue;
                int[] neighbours = _map.Neighbors(i);
                for (int n = 0; n < neighbours.Length; n++)
                {
                    int other = world.Provinces[neighbours[n]].Owner;
                    if (other != player.Id && other > 0) seen.Add(other);
                }
            }
            for (int i = 0; i < player.AtWarWith.Count; i++) seen.Add(player.AtWarWith[i]);
            for (int i = 0; i < player.Allies.Count; i++) seen.Add(player.Allies[i]);
            // a subject may share no border with its overlord, so it is listed by the relation, not the map
            List<byte> subjects = world.SubjectsOf(player.Id);
            for (int i = 0; i < subjects.Count; i++) seen.Add(subjects[i]);

            foreach (int otherId in seen)
            {
                byte otherByte = (byte)otherId;
                NationState other = world.Nation(otherByte);
                if (other == null) continue;
                List<object> actions = new List<object>();
                bool atWar = player.IsAtWarWith(otherByte);
                bool allied = player.IsAlliedWith(otherByte);
                actions.Add(Action("acceptpeace", "Offer white peace", atWar, atWar ? "No money, no land" : "Not at war"));
                actions.Add(Action("peacetribute", "Offer peace with tribute", atWar && player.Treasury >= 100,
                    atWar ? "They take 100 from your treasury" : "Not at war"));
                actions.Add(Action("acceptalliance", "Accept the alliance", !allied && !atWar,
                    atWar ? "You are at war" : (allied ? "You are already allies" : "It puts someone on your side")));
                actions.Add(Action("breaktreaty", "Break the treaty", allied, allied ? "It leaves a mark" : "No treaty"));
                actions.Add(Action("tribute", "Pay tribute", !atWar && player.Treasury >= 100,
                    player.Treasury >= 100 ? "100 from the treasury" : "Treasury is short"));
                actions.Add(Action("rebels", "Fund the rebels", !atWar && player.Treasury >= 50,
                    player.Treasury >= 50 ? "50 from the treasury" : "Treasury is short"));
                int mine = CountProvinces(world, player.Id);
                int theirs = CountProvinces(world, otherByte);
                bool canSubmit = !other.IsDefeated && other.Subject == SubjectKind.Independent &&
                                 player.Overlord == Subjects.NoOverlord &&
                                 (atWar || mine >= theirs * 2) && player.Treasury >= Subjects.DemandCost;
                string submitHint;
                if (other.Subject != SubjectKind.Independent) submitHint = "Under the protection of " + world.Nation(other.Overlord).Name;
                else if (player.Overlord != Subjects.NoOverlord) submitHint = "You are a subject yourself";
                else if (!atWar && mine < theirs * 2) submitHint = "Win a war against it, or be twice its size";
                else if (player.Treasury < Subjects.DemandCost) submitHint = "Treasury is short";
                else submitHint = Subjects.DemandCost + " from the treasury, and it fights with you";
                actions.Add(Action("submit", "Make it a subject", canSubmit, submitHint));
                rows.Add(new Dictionary<string, object>
                {
                    { "tag", other.Tag },
                    { "subject", (int)other.Subject },
                    { "subjectName", Subjects.NameArabicOf(other.Subject) },
                    { "allianceName", world.AllianceOf(otherByte) != null ? world.AllianceOf(otherByte).NameArabic : "" },
                    { "sameAlliance", world.AllianceOf(player.Id) != null && world.AllianceOf(player.Id).Contains(otherByte) },
                    { "overlordTag", other.Overlord != Subjects.NoOverlord && world.Nation(other.Overlord) != null
                        ? world.Nation(other.Overlord).Tag : "" },
                    { "overlordName", other.Overlord != Subjects.NoOverlord && world.Nation(other.Overlord) != null
                        ? world.Nation(other.Overlord).Name : "" },
                    { "name", other.Name },
                    { "nameArabic", other.NameArabic },
                    { "provinces", other.Id == player.Id ? 0 : CountProvinces(world, otherByte) },
                    { "grievance", other.Grievances[player.Id] },
                    { "ourGrievance", player.Grievances[otherByte] },
                    { "atWar", atWar },
                    { "ally", allied },
                    { "actions", actions }
                });
            }
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "diplomacy" },
                { "title", "Diplomacy" },
                { "rows", rows }
            };
        }

        /// <summary>The player's bloc and who else is in it.</summary>
        private static Dictionary<string, object> AlliancePayload(WorldState world, NationState player)
        {
            Alliance bloc = world.AllianceOf(player.Id);
            if (bloc == null) return null;
            List<object> others = new List<object>();
            for (int i = 0; i < bloc.Members.Count; i++)
            {
                NationState member = world.Nation(bloc.Members[i]);
                if (member == null || member.Id == player.Id) continue;
                others.Add(member.Name);
            }
            return new Dictionary<string, object>
            {
                { "name", bloc.NameArabic },
                { "emblem", bloc.Emblem },
                { "emblemTag", string.IsNullOrEmpty(bloc.LeadTag) ? StrongestMemberTag(world, bloc) : bloc.LeadTag },
                { "members", others.Count },
                { "names", others },
                { "note", "If someone attacks a member, the rest of the alliance joins the war — and you cannot declare war on your own member" }
            };
        }

        /// <summary>The console's buttons, with the world's cheat flag in front of them.</summary>
        private static List<object> CheatRows(WorldState world)
        {
            int underConstruction = ProvincesUnderConstruction(world);
            List<object> rows = new List<object>();
            for (int cheat = 1; cheat <= Cheats.Count; cheat++)
                rows.Add(new Dictionary<string, object>
                {
                    { "which", cheat },
                    { "label", Cheats.NameOf(cheat) },
                    { "labelArabic", Cheats.NameArabicOf(cheat) },
                    { "hint", Cheats.HintOf(cheat) },
                    { "hintArabic", Cheats.HintArabicOf(cheat) },
                    { "max", cheat == Cheats.Money ? Cheats.MaxMoney : (cheat == Cheats.Manpower ? Cheats.MaxManpower : 100) },
                    // the last cheat is a choice, not a typed number: how many of your own builds are running
                    { "options", cheat == Cheats.FinishBuilds ? Math.Max(underConstruction, ProvincesHeld(world)) : 0 }
                });
            return rows;
        }

        /// <summary>How many provinces the player holds at all: the console offers that many for the build cheat.</summary>
        private static int ProvincesHeld(WorldState world)
        {
            if (world == null) return 0;
            int count = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
                if (world.Provinces[p].Controller == world.PlayerNation) count++;
            return count;
        }

        /// <summary>How many provinces the player holds that have a building still going up.</summary>
        private static int ProvincesUnderConstruction(WorldState world)
        {
            if (world == null) return 0;
            int count = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != world.PlayerNation) continue;
                if (province.Building == 0 || province.BuildProgress >= 100) continue;
                count++;
            }
            return count;
        }

        /// <summary>Runs a console cheat and says back, in the player's words, what it did with the number he typed.</summary>
        private Dictionary<string, object> Cheat(int which, int value)
        {
            int before = ProvincesUnderConstruction(_sim == null ? null : _sim.World);
            Dictionary<string, object> response = Command(CommandType.ApplyCheat, 0, -1, -1, which, value);
            bool accepted = response.ContainsKey("accepted") && response["accepted"] is bool && (bool)response["accepted"];
            if (!accepted) return response;
            int after = ProvincesUnderConstruction(_sim == null ? null : _sim.World);
            string message;
            switch (which)
            {
                case Cheats.Money:
                    message = "أضفنا " + GrandStrategy.Sim.Narrative.ArabicText.Digits(value) + " للخزانة";
                    break;
                case Cheats.Manpower:
                    message = "أضفنا " + GrandStrategy.Sim.Narrative.ArabicText.Digits(value) + " جندي";
                    break;
                case Cheats.Stability:
                    message = "الاستقرار بقى " + GrandStrategy.Sim.Narrative.ArabicText.Digits(value);
                    break;
                case Cheats.FinishBuilds:
                    message = before - after > 0
                        ? "خلصنا البناء في " + GrandStrategy.Sim.Narrative.ArabicText.Digits(before - after) + " ولاية"
                        : "مفيش بناء شغال عندك دلوقتي";
                    break;
                default:
                    message = "";
                    break;
            }
            _lastMessage = message;
            response["message"] = message;
            return response;
        }

        /// <summary>A peace offer waiting for the player's answer.</summary>
        private static Dictionary<string, object> PeaceOfferPayload(WorldState world, NationState player)
        {
            if (player.PendingPeaceFrom == Subjects.NoOverlord) return null;
            NationState offerer = world.Nation(player.PendingPeaceFrom);
            if (offerer == null) return null;
            return new Dictionary<string, object>
            {
                { "tag", offerer.Tag },
                { "nameArabic", offerer.NameArabic },
                { "terms", "White peace: The war stops and everyone keeps their land" },
                { "daysLeft", player.PeaceExpiresTick > 0 ? (int)Math.Max(0, (player.PeaceExpiresTick - world.Tick) / 24) : -1 }
            };
        }

        /// <summary>A machine nation's demand for submission, when one is waiting for an answer.</summary>
        private static Dictionary<string, object> DemandPayload(WorldState world, NationState player)
        {
            if (player.PendingDemandFrom == Subjects.NoOverlord) return null;
            NationState demander = world.Nation(player.PendingDemandFrom);
            if (demander == null) return null;
            return new Dictionary<string, object>
            {
                { "tag", demander.Tag },
                { "nameArabic", demander.NameArabic },
                { "provinces", world.CountControlledBy(demander.Id) },
                { "terms", "You become their subject and they stop the war" },
                { "daysLeft", player.DemandExpiresTick > 0 ? (int)Math.Max(0, (player.DemandExpiresTick - world.Tick) / 24) : -1 },
                { "cost", "If you refuse: their anger rises by 60 and your stability falls by 5" }
            };
        }

        /// <summary>The nuclear programme as the nation drawer needs it: how far along, what it needs, and the
        /// one line saying why the fund button cannot be used.</summary>
        private static Dictionary<string, object> NuclearPayload(WorldState world, NationState player)
        {
            string reason;
            bool canFund = Nuclear.PrerequisiteMet(world, player, out reason) && player.Treasury >= Nuclear.FundCost;
            if (string.IsNullOrEmpty(reason) && player.Treasury < Nuclear.FundCost) reason = "Treasury is short: needs 60";
            return new Dictionary<string, object>
            {
                { "progress", (int)player.NuclearProgress },
                { "readyAt", Nuclear.ReadyAt },
                { "hasWarhead", player.HasWarhead },
                { "cost", Nuclear.FundCost },
                { "perStep", Nuclear.ProgressPerFunding },
                { "factories", Nuclear.FactoriesHeld(world, player.Id) },
                { "requiredFactories", Nuclear.RequiredFactories },
                { "canFund", canFund },
                { "hint", canFund ? "One step: +8 with nobody knowing" : reason },
                { "effect", Nuclear.EffectArabic }
            };
        }

        /// <summary>The province's faith breakdown as one Arabic line: the two largest, then the rest.</summary>
        private static string ReligionLine(ProvinceState province, int total)
        {
            List<int> order = new List<int>();
            for (int slot = 0; slot < province.Religion.Length; slot++)
                if (province.Religion[slot] > 0) order.Add(slot);
            order.Sort(delegate (int a, int b) { return province.Religion[b].CompareTo(province.Religion[a]); });
            string text = "";
            for (int i = 0; i < order.Count && i < 2; i++)
            {
                if (i > 0) text += " · ";
                text += GrandStrategy.Sim.Map.ReligionSlot.NameArabic[order[i]] + " " +
                        ArabicText.Digits(province.Religion[order[i]] * 100 / total) + "%";
            }
            if (order.Count > 2) text += " · others " + ArabicText.Digits(order.Count - 2) + " faiths";
            return text;
        }

        private static int CountProvinces(WorldState world, byte nation)
        {
            int count = 0;
            for (int i = 0; i < world.Provinces.Length; i++) if (world.Provinces[i].Owner == nation) count++;
            return count;
        }

        private Dictionary<string, object> WhyPanel()
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            Explanation explanation = null;
            for (int i = world.Decisions.All.Count - 1; i >= 0 && explanation == null; i--)
            {
                DecisionRecord record = world.Decisions.All[i];
                if (record.TargetNation != world.PlayerNation) continue;
                if (record.Nation == world.PlayerNation) continue;
                if (record.Action != ActionType.AttackProvince) continue;
                explanation = ExplanationPanel.Explain(world, record.Nation, world.PlayerNation, record.Action);
            }
            // Nothing was attacked yet: explain the most recent hostile decision instead of showing nothing.
            for (int i = world.Decisions.All.Count - 1; i >= 0 && explanation == null; i--)
            {
                DecisionRecord record = world.Decisions.All[i];
                if (record.TargetNation != world.PlayerNation) continue;
                if (record.Nation == world.PlayerNation) continue;
                explanation = ExplanationPanel.Explain(world, record.Nation, world.PlayerNation, record.Action);
            }
            if (explanation == null)
            {
                return new Dictionary<string, object>
                {
                    { "ok", true }, { "kind", "why" },
                    { "why", new Dictionary<string, object>
                        {
                            { "title", "Why did it attack me?" },
                            { "empty", true },
                            { "lines", new List<object> { "No hostile decision against you yet.. Every decision any nation takes is logged, so when it happens the details show up here.." } },
                            { "linesArabic", new List<object> { "مفيش قرار عدائي ضدك لحد دلوقتي. كل قرار أي دولة بتاخده بيتسجل، فلما يحصل هتلاقي تفاصيله هنا." } },
                            { "factors", new List<object>() },
                            { "alternatives", new List<object>() },
                            { "counterfactuals", new List<object>() }
                        }
                    }
                };
            }

            List<object> factors = new List<object>();
            for (int i = 0; i < explanation.Factors.Count; i++)
            {
                factors.Add(new Dictionary<string, object>
                {
                    { "label", explanation.Factors[i].Label },
                    { "labelArabic", explanation.Factors[i].LabelArabic },
                    { "points", Math.Round(explanation.Factors[i].Points, 1) }
                });
            }
            List<object> alternatives = new List<object>();
            for (int i = 0; i < explanation.Alternatives.Count; i++)
            {
                alternatives.Add(new Dictionary<string, object>
                {
                    { "label", explanation.Alternatives[i].Label },
                    { "labelArabic", explanation.Alternatives[i].LabelArabic },
                    { "score", Math.Round(explanation.Alternatives[i].Score, 1) }
                });
            }
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "why" },
                { "why", new Dictionary<string, object>
                    {
                        { "title", "Why did it attack me?" },
                        { "empty", false },
                        { "summary", explanation.Summary },
                        { "summaryArabic", explanation.SummaryArabic },
                        { "actor", explanation.NationName },
                        { "target", explanation.TargetName },
                        { "action", explanation.ActionLabel },
                        { "actionArabic", explanation.ActionLabelArabic },
                        { "date", explanation.DateText },
                        { "score", explanation.ScoreText },
                        { "weights", new Dictionary<string, object>
                            {
                                { "aggression", Math.Round(explanation.WeightAggression, 2) },
                                { "caution", Math.Round(explanation.WeightCaution, 2) },
                                { "trade", Math.Round(explanation.WeightTrade, 2) },
                                { "revenge", Math.Round(explanation.WeightRevenge, 2) }
                            }
                        },
                        { "factors", factors },
                        { "alternatives", alternatives },
                        { "counterfactuals", explanation.Counterfactuals },
                        { "counterfactualsArabic", explanation.CounterfactualsArabic },
                        { "lines", new List<object> { explanation.Summary } },
                        { "linesArabic", new List<object> { explanation.SummaryArabic } }
                    }
                }
            };
        }

        /// <summary>
        /// The parliament screen: the form of government, who governs, the seat split, when the country next votes,
        /// and the last few things the street and the courts did. Every number is read from the running world.
        /// </summary>


        /// <summary>The central bank: the one lever the government holds, what prices are doing, and what that
        /// costs the treasury it actually collects.</summary>
        private static string MinisterNameEnglish(int portfolio)
        {
            switch (portfolio)
            {
                case 0: return "Finance";
                case 1: return "Defence";
                case 2: return "Interior";
                default: return "Foreign Affairs";
            }
        }

        /// <summary>What the people remember, and what it is costing in order right now.</summary>
        private Dictionary<string, object> PeopleMemoryPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            GrandStrategy.Sim.Narrative.PeopleMemoryReport report = GrandStrategy.Sim.Narrative.PeopleMemory.Of(_sim, player);
            result["ok"] = true;
            result["kind"] = "memory-people";
            result["occupied"] = report.OccupiedProvinces;
            result["unrest"] = report.UnrestFromMemory;
            result["floor"] = GrandStrategy.Sim.Narrative.PeopleMemory.UnrestFloor;
            result["months"] = GrandStrategy.Sim.Narrative.PeopleMemory.MonthsOfLivingMemory;
            List<object> lines = new List<object>();
            for (int i = 0; i < report.Recent.Count; i++)
                lines.Add(new Dictionary<string, object>
                {
                    { "text", report.Recent[i].Text },
                    { "province", report.Recent[i].ProvinceName },
                    { "provinceAr", report.Recent[i].ProvinceNameArabic }
                });
            // when no province has written memory yet, the people still remember what the country lived through:
            // the world's own record of the last month, in the same words the log shows
            if (lines.Count == 0)
            {
                long from = Math.Max(0, world.Tick - GrandStrategy.Sim.Core.GameTime.TicksPerDay * 30);
                List<GrandStrategy.Sim.Narrative.DigestLine> digest =
                    GrandStrategy.Sim.Narrative.EventProse.Digest(world, from, world.Tick, player.Id, 3);
                for (int i = digest.Count - 1; i >= 0; i--)
                    lines.Add(new Dictionary<string, object>
                    {
                        { "text", digest[i].Text }, { "province", "" }, { "provinceAr", "" }
                    });
            }
            result["lines"] = lines;
            List<object> grievances = new List<object>();
            for (int i = 0; i < report.Grievances.Count && i < 3; i++)
                grievances.Add(new Dictionary<string, object>
                {
                    { "name", report.Grievances[i].Key.Name },
                    { "nameAr", report.Grievances[i].Key.NameArabic },
                    { "value", report.Grievances[i].Value }
                });
            result["grievances"] = grievances;
            return result;
        }

        /// <summary>The decision card on the player's desk, with its real answers.</summary>
        private Dictionary<string, object> CardPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            GrandStrategy.Sim.Narrative.Card card = GrandStrategy.Sim.Narrative.DecisionCards.ById(world.PendingCard);
            result["ok"] = true;
            result["kind"] = "card";
            result["pending"] = card != null;
            result["treasury"] = world.Nation(world.PlayerNation).Treasury;
            if (card == null) return result;
            result["id"] = card.Id;
            result["title"] = card.TitleEnglish;
            result["titleAr"] = card.TitleArabic;
            result["body"] = card.BodyEnglish;
            result["bodyAr"] = card.BodyArabic;
            List<object> options = new List<object>();
            for (int i = 0; i < card.Options.Length; i++)
            {
                GrandStrategy.Sim.Narrative.CardOption option = card.Options[i];
                options.Add(new Dictionary<string, object>
                {
                    { "index", i },
                    { "text", option.TextEnglish },
                    { "textAr", option.TextArabic },
                    { "result", option.ResultArabic },
                    { "treasury", option.Treasury },
                    { "stability", option.Stability },
                    { "unrest", option.Unrest },
                    { "literacy", option.Literacy },
                    { "health", option.Health }
                });
            }
            result["options"] = options;
            result["expiry"] = GrandStrategy.Sim.Narrative.DecisionCards.ExpiryMonths;
            result["expiresIn"] = Math.Max(0, GrandStrategy.Sim.Narrative.DecisionCards.ExpiryMonths -
                (int)((world.Tick - world.PendingCardSince) / Math.Max(1, _sim.Config.EconomyTicks)));
            return result;
        }

        /// <summary>How well the country is joined up, and where the next road should go.</summary>
        private Dictionary<string, object> InfrastructurePanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            GrandStrategy.Sim.Economy.InfrastructureReport report = GrandStrategy.Sim.Economy.Infrastructure.Of(_sim, player);
            result["ok"] = true;
            result["kind"] = "infrastructure";
            result["provinces"] = report.Provinces;
            result["roads"] = report.Roads;
            result["railways"] = report.Railways;
            result["ports"] = report.Ports;
            result["forts"] = report.Forts;
            result["supply"] = report.AverageSupply;
            result["march"] = report.AverageMarch;
            BuildingSpec road = GrandStrategy.Sim.Economy.Buildings.Of(GrandStrategy.Sim.Economy.BuildingKind.Roads);
            BuildingSpec rail = GrandStrategy.Sim.Economy.Buildings.Of(GrandStrategy.Sim.Economy.BuildingKind.Railway);
            result["roadCost"] = road == null ? 0 : road.Cost;
            result["railCost"] = rail == null ? 0 : rail.Cost;
            List<object> weakest = new List<object>();
            for (int i = 0; i < report.Weakest.Count; i++)
                weakest.Add(new Dictionary<string, object>
                {
                    { "name", report.Weakest[i].Name }, { "nameAr", report.Weakest[i].NameArabic },
                    { "supply", (int)report.Weakest[i].SupplyLevel }, { "population", report.Weakest[i].Population }
                });
            result["weakest"] = weakest;
            return result;
        }

        /// <summary>What the factories are, what they make, and what the armies ask of them.</summary>
        private Dictionary<string, object> IndustryPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            GrandStrategy.Sim.Economy.IndustryReport report = GrandStrategy.Sim.Economy.Industry.Of(_sim, player);
            result["ok"] = true;
            result["kind"] = "industry";
            result["civilian"] = report.CivilianFactories;
            result["military"] = report.MilitaryFactories;
            result["goods"] = report.Goods;
            result["demand"] = report.GoodsDemand;
            result["weapons"] = report.Weapons;
            result["steel"] = Math.Round(report.SteelRatio * 100);
            result["needed"] = report.WeaponsNeeded;
            result["stock"] = player.Weapons;
            result["convertCost"] = report.ConvertCost;
            result["convertMonths"] = report.ConvertMonths;
            result["treasury"] = player.Treasury;
            // the first finished civilian factory, which is what the convert button would use
            int candidate = -1;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != player.Id) continue;
                if (province.Building != (byte)GrandStrategy.Sim.Economy.BuildingKind.CivilianFactory) continue;
                if (province.BuildProgress < 100) continue;
                candidate = p;
                break;
            }
            result["candidate"] = candidate;
            result["candidateName"] = candidate >= 0 ? world.Provinces[candidate].Name : "";
            result["candidateNameAr"] = candidate >= 0 ? world.Provinces[candidate].NameArabic : "";
            result["canConvert"] = candidate >= 0 && player.Treasury >= report.ConvertCost;
            // what the missing coal and iron cost the line, in the same numbers the monthly run uses
            GrandStrategy.Sim.Economy.ResourceLine[] resources = GrandStrategy.Sim.Economy.Resources.Compute(world, player);
            result["weaponsPercent"] = Math.Round(GrandStrategy.Sim.Economy.Resources.WeaponsMultiplier(resources) * 100);
            result["goodsPercent"] = Math.Round(GrandStrategy.Sim.Economy.Resources.GoodsMultiplier(resources) * 100);
            List<object> plants = new List<object>();
            for (int p = 0; p < world.Provinces.Length && plants.Count < 2; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != player.Id) continue;
                if (province.Building != (byte)GrandStrategy.Sim.Economy.BuildingKind.MilitaryIndustry) continue;
                plants.Add(new Dictionary<string, object>
                {
                    { "name", province.Name }, { "nameAr", province.NameArabic },
                    { "weapons", province.Weapons }, { "done", province.BuildProgress >= 100 }
                });
            }
            result["plants"] = plants;
            return result;
        }

        /// <summary>The men who run the country and command its armies, and how close each is to taking an offer.</summary>
        private Dictionary<string, object> CharactersPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "characters";
            List<object> ministers = new List<object>();
            for (int m = 0; m < player.Ministers.Length; m++)
            {
                Minister minister = player.Ministers[m];
                if (minister == null) continue;
                ministers.Add(new Dictionary<string, object>
                {
                    { "portfolio", m },
                    { "name", MinisterNameEnglish(m) },
                    { "nameAr", GrandStrategy.Sim.World.Ministries.NameOf(m) },
                    { "competence", minister.Competence },
                    { "loyalty", minister.Loyalty },
                    { "risk", minister.Loyalty <= GrandStrategy.Sim.Politics.Betrayal.LoyaltyToListen }
                });
            }
            result["ministers"] = ministers;
            List<object> generals = new List<object>();
            for (int g = 0; g < world.Generals.Count; g++)
            {
                General general = world.Generals[g];
                if (general.Nation != player.Id) continue;
                int strength = 0;
                for (int a = 0; a < world.Armies.Count; a++)
                    if (world.Armies[a].GeneralId == general.Id) strength += world.Armies[a].Strength;
                generals.Add(new Dictionary<string, object>
                {
                    { "id", general.Id }, { "name", general.NameKey },
                    { "skill", (int)general.Skill }, { "loyalty", (int)general.Loyalty }, { "strength", strength },
                    { "risk", general.Loyalty <= GrandStrategy.Sim.Politics.Betrayal.LoyaltyToListen }
                });
            }
            generals.Sort(delegate (object a, object b)
            {
                int la = (int)((Dictionary<string, object>)a)["loyalty"];
                int lb = (int)((Dictionary<string, object>)b)["loyalty"];
                return la.CompareTo(lb);
            });
            result["generals"] = generals;
            result["atRisk"] = GrandStrategy.Sim.Politics.Betrayal.AtRisk(world, player.Id);
            result["giftCost"] = GrandStrategy.Sim.Politics.Betrayal.GiftCost;
            result["giftLoyalty"] = GrandStrategy.Sim.Politics.Betrayal.GiftLoyalty;
            result["listenAt"] = GrandStrategy.Sim.Politics.Betrayal.LoyaltyToListen;
            result["treasury"] = player.Treasury;
            return result;
        }

        /// <summary>Schools and hospitals: what the country can read, how well it lives, and what that costs.</summary>
        private Dictionary<string, object> SocietyPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "society";
            result["literacy"] = GrandStrategy.Sim.World.Society.LiteracyOf(world, player.Id);
            result["health"] = GrandStrategy.Sim.World.Society.HealthOf(world, player.Id);
            result["educationSpend"] = player.EducationSpend;
            result["healthSpend"] = player.HealthSpend;
            result["maxSpend"] = GrandStrategy.Sim.World.Society.MaxSpend;
            result["growAt"] = GrandStrategy.Sim.World.Society.SpendToGrow;
            result["cost"] = GrandStrategy.Sim.World.Society.MonthlyCost(world, player);
            result["treasury"] = player.Treasury;
            result["research"] = GrandStrategy.Sim.Science.ResearchSystem.PointsPerMonth(world, player.Id);
            List<object> worst = new List<object>();
            List<KeyValuePair<int, ProvinceState>> ranked = new List<KeyValuePair<int, ProvinceState>>();
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                ProvinceState province = world.Provinces[p];
                if (province.Controller != player.Id) continue;
                // the provinces where the number reaches the most people come first
                ranked.Add(new KeyValuePair<int, ProvinceState>(province.Population, province));
            }
            ranked.Sort(delegate (KeyValuePair<int, ProvinceState> a, KeyValuePair<int, ProvinceState> b)
            {
                int byValue = b.Key.CompareTo(a.Key);
                return byValue != 0 ? byValue : a.Value.Id.CompareTo(b.Value.Id);
            });
            for (int i = 0; i < ranked.Count && i < 3; i++)
                worst.Add(new Dictionary<string, object>
                {
                    { "name", ranked[i].Value.Name }, { "nameAr", ranked[i].Value.NameArabic },
                    { "literacy", ranked[i].Value.Literacy }, { "health", ranked[i].Value.Health },
                    { "population", ranked[i].Value.Population }
                });
            result["worst"] = worst;
            return result;
        }

        /// <summary>The world editor: the province in front of the player and what it is worth right now.</summary>
        private Dictionary<string, object> EditorPanel(int provinceId)
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            if (provinceId < 0 || provinceId >= world.Provinces.Length)
            {
                if (world.SelectedProvinces.Count > 0) provinceId = world.SelectedProvinces[0];
                else provinceId = player.CapitalProvince;
            }
            if (provinceId < 0 || provinceId >= world.Provinces.Length) { result["ok"] = false; return result; }
            ProvinceState province = world.Provinces[provinceId];
            NationState owner = world.Nation(province.Owner);
            result["ok"] = true;
            result["kind"] = "editor";
            result["province"] = province.Id;
            result["name"] = province.Name;
            result["nameAr"] = province.NameArabic;
            result["ownerTag"] = owner != null ? owner.Tag : "";
            result["ownerName"] = owner != null ? owner.Name : "";
            result["ownerNameAr"] = owner != null ? owner.NameArabic : "";
            result["population"] = province.Population;
            result["wealth"] = province.Wealth;
            result["unrest"] = province.Unrest;
            result["mine"] = province.Owner == player.Id;
            result["playerTag"] = player.Tag;
            // what the province actually makes a month, so the editor shows the consequence of the numbers, not just them
            result["water"] = Math.Round(GrandStrategy.Sim.Economy.ProductionSystem.WaterOutput(_sim, province), 1);
            SimulationConfig config = _sim.Config;
            result["waterNeed"] = Math.Round(Math.Max(1.0, province.Population / (double)config.PeoplePerWaterUnit), 1);
            result["foodNeed"] = Math.Round(Math.Max(1.0, province.Population / (double)config.PeoplePerFoodUnit), 1);
            result["goods"] = Math.Round(Math.Max(1.0, province.Wealth * config.GoodsPerWealth), 1);
            List<object> neighbours = new List<object>();
            if (_map != null && provinceId < _map.Provinces.Length)
            {
                int[] next = _map.Neighbors(provinceId);
                for (int n = 0; n < next.Length && neighbours.Count < 4; n++)
                {
                    ProvinceState other = world.Provinces[next[n]];
                    NationState otherOwner = world.Nation(other.Owner);
                    neighbours.Add(new Dictionary<string, object>
                    {
                        { "name", other.Name }, { "nameAr", other.NameArabic },
                        { "ownerName", otherOwner != null ? otherOwner.Name : "" },
                        { "ownerNameAr", otherOwner != null ? otherOwner.NameArabic : "" }
                    });
                }
            }
            result["neighbours"] = neighbours;
            result["maxPopulation"] = GrandStrategy.Sim.World.WorldEditor.MaxPopulation;
            result["maxWealth"] = GrandStrategy.Sim.World.WorldEditor.MaxWealth;
            return result;
        }

        /// <summary>The ports a nation holds, what they collect at the tariff it set, and what that tariff costs it.</summary>
        private Dictionary<string, object> CustomsPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "customs";
            result["ports"] = GrandStrategy.Sim.Economy.Customs.Ports(world, player.Id, _map);
            result["tariff"] = player.TariffRate;
            result["max"] = GrandStrategy.Sim.Economy.Customs.MaxTariff;
            result["threshold"] = GrandStrategy.Sim.Economy.Customs.SmugglingThreshold;
            result["default"] = GrandStrategy.Sim.Economy.Customs.DefaultTariff;
            result["revenue"] = Math.Round(GrandStrategy.Sim.Economy.Customs.Revenue(world, player, _map));
            List<object> ports = new List<object>();
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != player.Id) continue;
                if (province.Building != (byte)GrandStrategy.Sim.Economy.BuildingKind.Port) continue;
                if (_map != null && i < _map.Provinces.Length && !_map.Provinces[i].IsCoastal) continue;
                ports.Add(new Dictionary<string, object>
                {
                    { "name", province.Name }, { "nameAr", province.NameArabic },
                    { "wealth", province.Wealth },
                    { "unrest", province.Unrest }
                });
            }
            result["portList"] = ports;
            result["smuggling"] = player.TariffRate > GrandStrategy.Sim.Economy.Customs.SmugglingThreshold;
            return result;
        }

        /// <summary>The water a nation makes against the water its people drink, and the dams behind both numbers.</summary>
        /// <summary>Every war the player is in, with the score, the goal, and what each term on the table would be
        /// answered right now. The numbers come from the simulation, so the screen cannot promise what the engine
        /// will refuse.</summary>
        /// <summary>The alliances and the sea war on one screen: who is with you and how close they are to walking
        /// out, and what your blockade is doing to each enemy's money and supply. Every number is the engine's.</summary>
        /// <summary>The national focus tree: the three paths, what each focus costs in months and pays, and which
        /// ones are open now. The state of every row is the engine's answer, not the screen's guess.</summary>
        private Dictionary<string, object> FocusPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "focus";
            Focus running = FocusTree.ById(player.FocusId);
            result["currentId"] = player.FocusId;
            result["currentName"] = running != null ? running.NameAr : "";
            result["currentProgress"] = player.FocusProgress;

            List<object> paths = new List<object>();
            for (byte path = 0; path < 3; path++)
            {
                List<object> rows = new List<object>();
                for (int i = 0; i < FocusTree.All.Length; i++)
                {
                    Focus focus = FocusTree.All[i];
                    if (focus.Path != path) continue;
                    string state;
                    string reason = "";
                    if (GrandStrategy.Sim.Politics.FocusSystem.IsDone(player, focus.Id)) state = "done";
                    else if (player.FocusId == focus.Id) state = "running";
                    else
                    {
                        // the row says whether the path is open to it, not whether a focus is already running:
                        // pressing one now answers that with the engine's own words
                        bool prereq = focus.Requires == 0 || GrandStrategy.Sim.Politics.FocusSystem.IsDone(player, focus.Requires);
                        state = prereq ? "available" : "locked";
                        if (!prereq)
                        {
                            Focus before = FocusTree.ById(focus.Requires);
                            reason = "لازم " + (before != null ? before.NameAr : "اللي قبله") + " الأول";
                        }
                    }
                    rows.Add(new Dictionary<string, object>
                    {
                        { "id", focus.Id }, { "name", focus.NameAr }, { "months", focus.Months },
                        { "effect", focus.EffectAr }, { "state", state }, { "reason", reason },
                        { "progress", player.FocusId == focus.Id ? (int)player.FocusProgress : 0 }
                    });
                }
                paths.Add(new Dictionary<string, object>
                {
                    { "path", (int)path },
                    { "name", FocusTree.PathName(path) },
                    { "rows", rows }
                });
            }
            result["paths"] = paths;
            return result;
        }

        private Dictionary<string, object> CoalitionPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "coalition";

            List<object> allies = new List<object>();
            Alliance bloc = world.AllianceOf(player.Id);
            if (bloc != null)
            {
                for (int i = 0; i < bloc.Members.Count; i++)
                {
                    byte member = bloc.Members[i];
                    if (member == player.Id) continue;
                    NationState ally = world.Nation(member);
                    if (ally == null) continue;
                    int fighting = 0;
                    List<string> enemies = new List<string>();
                    for (int w = 0; w < ally.AtWarWith.Count; w++)
                    {
                        byte foe = ally.AtWarWith[w];
                        if (!player.IsAtWarWith(foe)) continue;
                        NationState other = world.Nation(foe);
                        if (other == null) continue;
                        fighting++;
                        if (enemies.Count < 3) enemies.Add(other.NameArabic);
                    }
                    allies.Add(new Dictionary<string, object>
                    {
                        { "tag", member < _map.Nations.Length ? _map.Nations[member].Tag : "" },
                        { "name", ally.Name }, { "nameAr", ally.NameArabic },
                        { "bloc", bloc.NameArabic ?? "" },
                        { "strength", GrandStrategy.Sim.Diplomacy.AllyBetrayal.Strength(world, member) },
                        { "mine", GrandStrategy.Sim.Diplomacy.AllyBetrayal.Strength(world, player.Id) },
                        { "risk", GrandStrategy.Sim.Diplomacy.AllyBetrayal.Risk(world, member, player.Id) },
                        { "exhaustion", ally.WarExhaustion },
                        { "fighting", fighting }, { "enemies", enemies },
                        { "aidCost", 40 }
                    });
                }
            }
            result["allies"] = allies;

            // the sea: what our fleets on blockade are doing to each enemy, and what they have to stop it with
            int myFleets = 0, myBlockaders = 0;
            for (int f = 0; f < world.Fleets.Count; f++)
            {
                Fleet fleet = world.Fleets[f];
                if (fleet.Nation != player.Id || fleet.Ships <= 0) continue;
                myFleets++;
                if (fleet.Mission == FleetMission.Blockade) myBlockaders++;
            }
            result["myFleets"] = myFleets;
            result["myBlockaders"] = myBlockaders;

            List<object> enemies2 = new List<object>();
            for (int w = 0; w < player.AtWarWith.Count && enemies2.Count < 6; w++)
            {
                byte foe = player.AtWarWith[w];
                NationState other = world.Nation(foe);
                if (other == null) continue;
                int blockaders = 0, escorts = 0;
                for (int f = 0; f < world.Fleets.Count; f++)
                {
                    Fleet fleet = world.Fleets[f];
                    if (fleet.Ships <= 0) continue;
                    if (fleet.Nation == foe)
                    {
                        if (fleet.Mission == FleetMission.Escort) escorts++;
                        continue;
                    }
                    if (fleet.Nation != player.Id || fleet.Mission != FleetMission.Blockade) continue;
                    if (fleet.ProvinceId < 0 || fleet.ProvinceId >= world.Provinces.Length) continue;
                    if (world.Provinces[fleet.ProvinceId].Controller != foe) continue;
                    blockaders++;
                }
                double multiplier = GrandStrategy.Sim.Military.NavySystem.BlockadeMultiplier(world, foe);
                enemies2.Add(new Dictionary<string, object>
                {
                    { "tag", foe < _map.Nations.Length ? _map.Nations[foe].Tag : "" },
                    { "name", other.Name }, { "nameAr", other.NameArabic },
                    { "percent", (int)Math.Round((1.0 - multiplier) * 100.0) },
                    { "blockaders", blockaders }, { "escorts", escorts },
                    { "coast", CoastCount(foe) }
                });
            }
            result["enemies"] = enemies2;
            return result;
        }

        /// <summary>How many of a nation's provinces sit on water: the coast a blockade has to be laid on.</summary>
        private int CoastCount(byte nation)
        {
            WorldState world = _sim.World;
            int coast = 0;
            for (int p = 0; p < world.Provinces.Length; p++)
            {
                if (world.Provinces[p].Owner != nation) continue;
                if (_sim.Sea.Count(p) > 0) coast++;
            }
            return coast;
        }

        private Dictionary<string, object> WarPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "warscreen";
            result["treasury"] = player.Treasury;
            result["exhaustion"] = player.WarExhaustion;
            List<War> running = world.WarsOf(player.Id);
            List<object> wars = new List<object>();
            for (int i = 0; i < running.Count; i++)
            {
                War war = running[i];
                byte enemy = war.Other(player.Id);
                NationState other = world.Nation(enemy);
                if (other == null) continue;
                int score = WarScore.For(_sim, war, player.Id);
                Dictionary<string, object> row = new Dictionary<string, object>();
                row["tag"] = enemy < _map.Nations.Length ? _map.Nations[enemy].Tag : "";
                row["name"] = other.Name;
                row["nameAr"] = other.NameArabic;
                row["goal"] = WarScore.GoalArabic(war.Goal);
                row["score"] = score;
                row["enemyScore"] = 100 - score;
                row["held"] = WarScore.Held(_sim, war);
                row["land"] = WarScore.Land(world, enemy);
                row["months"] = (int)((world.Tick - war.StartTick) / (24L * 30L));
                row["explain"] = WarScore.ExplainArabic(_sim, war, player.Id);
                row["theirExhaustion"] = other.WarExhaustion;
                row["theirTreasury"] = other.Treasury;

                // the provinces the player could hand over for a settlement
                List<object> cede = new List<object>();
                for (int p = 0; p < world.Provinces.Length && cede.Count < 12; p++)
                {
                    ProvinceState province = world.Provinces[p];
                    if (province.Owner != player.Id || province.Controller != player.Id || province.IsCapital) continue;
                    cede.Add(new Dictionary<string, object>
                    {
                        { "id", p }, { "name", province.Name }, { "nameAr", province.NameArabic }
                    });
                }
                row["cede"] = cede;

                List<object> terms = new List<object>();
                int tribute = Math.Min(player.Treasury, Math.Max(100, (int)Math.Round(other.Treasury / 10.0)));
                terms.Add(TermRow(_sim, player, other, PeaceTerm.Truce, 0, -1));
                terms.Add(TermRow(_sim, player, other, PeaceTerm.White, 0, -1));
                terms.Add(TermRow(_sim, player, other, PeaceTerm.Tribute, tribute, -1));
                terms.Add(TermRow(_sim, player, other, PeaceTerm.CedeProvince, 0,
                    cede.Count > 0 ? (int)((Dictionary<string, object>)cede[0])["id"] : -1));
                row["terms"] = terms;

                List<object> claimable = new List<object>();
                List<object> mineClaims = new List<object>();
                for (int p = 0; p < world.Provinces.Length; p++)
                {
                    ProvinceState province = world.Provinces[p];
                    if (province.ClaimedBy == player.Id)
                    {
                        mineClaims.Add(new Dictionary<string, object>
                        {
                            { "id", p }, { "name", province.Name }, { "nameAr", province.NameArabic }
                        });
                        continue;
                    }
                    if (claimable.Count >= 8) continue;
                    if (province.Owner != enemy && province.Controller != enemy) continue;
                    string reason;
                    if (!GrandStrategy.Sim.Diplomacy.Claims.CanClaim(_sim, player, province, out reason)) continue;
                    claimable.Add(new Dictionary<string, object>
                    {
                        { "id", p }, { "name", province.Name }, { "nameAr", province.NameArabic }
                    });
                }
                // the ground held, and what each province costs to keep: resistance rises without a garrison
                List<object> heldProvinces = new List<object>();
                for (int p = 0; p < world.Provinces.Length && heldProvinces.Count < 6; p++)
                {
                    ProvinceState province = world.Provinces[p];
                    if (province.Owner != enemy || province.Controller != player.Id) continue;
                    bool garrison = false;
                    List<Army> standing = world.ArmiesIn(province.Id);
                    for (int a = 0; a < standing.Count; a++)
                        if (standing[a].Nation == player.Id && standing[a].Strength > 0) { garrison = true; break; }
                    heldProvinces.Add(new Dictionary<string, object>
                    {
                        { "id", p }, { "name", province.Name }, { "nameAr", province.NameArabic },
                        { "resistance", province.Resistance }, { "garrison", garrison }
                    });
                }
                row["heldProvinces"] = heldProvinces;
                row["claimable"] = claimable;
                row["myClaims"] = mineClaims;
                wars.Add(row);
            }
            result["wars"] = wars;
            return result;
        }

        private Dictionary<string, object> TermRow(Simulation simulation, NationState player, NationState other,
            GrandStrategy.Sim.Diplomacy.PeaceTerm term, int tribute, int provinceId)
        {
            int score, demand;
            bool accepts = GrandStrategy.Sim.Diplomacy.DiplomacySystem.WouldAcceptTerms(simulation, player, other,
                term, tribute, provinceId, out score, out demand);
            Dictionary<string, object> row = new Dictionary<string, object>();
            row["id"] = term == GrandStrategy.Sim.Diplomacy.PeaceTerm.Truce ? "truce"
                : term == GrandStrategy.Sim.Diplomacy.PeaceTerm.White ? "peace"
                : term == GrandStrategy.Sim.Diplomacy.PeaceTerm.Tribute ? "peacetribute" : "peacecede";
            row["label"] = GrandStrategy.Sim.Diplomacy.PeaceTerms.NameArabic(term);
            row["accepts"] = accepts;
            row["need"] = demand;
            row["score"] = score;
            row["tribute"] = tribute;
            row["province"] = provinceId;
            row["reason"] = accepts ? "" : GrandStrategy.Sim.Diplomacy.PeaceTerms.RefusalArabic(simulation, other, player, term);
            return row;
        }

        private Dictionary<string, object> WaterPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            GrandStrategy.Sim.Economy.WaterReport report = GrandStrategy.Sim.Economy.WaterSystem.Of(_sim, player);
            result["ok"] = true;
            result["kind"] = "water";
            result["supply"] = Math.Round(report.Supply);
            result["need"] = Math.Round(report.Need);
            result["percent"] = Math.Round(report.Percent);
            List<object> dams = new List<object>();
            for (int i = 0; i < report.Dams.Count; i++)
            {
                ProvinceState dam = report.Dams[i];
                dams.Add(new Dictionary<string, object>
                {
                    { "name", dam.Name }, { "nameAr", dam.NameArabic },
                    { "finished", dam.BuildProgress >= 100 }, { "progress", dam.BuildProgress }
                });
            }
            result["dams"] = dams;
            List<object> stressed = new List<object>();
            for (int i = 0; i < report.Stressed.Count; i++)
            {
                ProvinceState province = report.Stressed[i];
                double need = Math.Max(1.0, province.Population / (double)_sim.Config.PeoplePerWaterUnit);
                double supply = GrandStrategy.Sim.Economy.ProductionSystem.WaterOutput(_sim, province);
                stressed.Add(new Dictionary<string, object>
                {
                    { "name", province.Name }, { "nameAr", province.NameArabic },
                    { "percent", Math.Round(Math.Min(100.0, supply / need * 100.0)) },
                    // the ratio alone cannot tell the crowded province from the empty one: every undammed province
                    // sits at the same percentage, so the row carries the population that makes it hurt
                    { "population", province.Population }
                });
            }
            result["stressed"] = stressed;
            result["damBonus"] = Math.Round((GrandStrategy.Sim.Economy.ProductionSystem.DamOwnBonus - 1) * 100);
            result["damCost"] = Math.Round((1 - GrandStrategy.Sim.Economy.ProductionSystem.DamNeighbourCost) * 100);
            return result;
        }

        /// <summary>What the country digs up against what it needs, in thousand tonnes a month.</summary>
        private Dictionary<string, object> ResourcesPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "resources";
            GrandStrategy.Sim.Economy.ResourceLine[] lines = GrandStrategy.Sim.Economy.Resources.Compute(world, player);
            List<object> rows = new List<object>();
            for (int k = 0; k < GrandStrategy.Sim.Economy.Resources.KindCount; k++)
            {
                Dictionary<string, object> row = new Dictionary<string, object>();
                row["name"] = GrandStrategy.Sim.Economy.Resources.NamesEn[k];
                row["nameAr"] = GrandStrategy.Sim.Economy.Resources.NamesAr[k];
                row["output"] = Math.Round(lines[k].Output, 1);
                row["need"] = Math.Round(lines[k].Need, 1);
                row["ratio"] = Math.Round(lines[k].Ratio, 3);
                int biggest = GrandStrategy.Sim.Economy.Resources.BiggestProducer(world, player,
                    (GrandStrategy.Sim.Economy.ResourceKind)k);
                row["top"] = biggest >= 0 ? world.Provinces[biggest].Name : "";
                row["topAr"] = biggest >= 0 ? world.Provinces[biggest].NameArabic : "";
                rows.Add(row);
            }
            result["rows"] = rows;
            result["weapons"] = Math.Round(GrandStrategy.Sim.Economy.Resources.WeaponsMultiplier(lines) * 100);
            result["goods"] = Math.Round(GrandStrategy.Sim.Economy.Resources.GoodsMultiplier(lines) * 100);
            double income = 0;
            for (int k = 0; k < GrandStrategy.Sim.Economy.Resources.KindCount; k++)
                if (lines[k].Output > lines[k].Need) income += lines[k].Output - lines[k].Need;
            result["surplus"] = Math.Round(income, 1);
            result["tag"] = player.Tag;
            return result;
        }

        private Dictionary<string, object> BankPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "bank";
            result["rate"] = player.InterestRate;
            result["neutral"] = GrandStrategy.Sim.Economy.CentralBank.NeutralRate;
            result["inflation"] = player.Inflation;
            result["incomeMultiplier"] = Math.Round(GrandStrategy.Sim.Economy.CentralBank.IncomeMultiplier(world, player.Id), 3);
            int target = GrandStrategy.Sim.Economy.CentralBank.BaseInflation +
                         (player.Treasury < 0 ? GrandStrategy.Sim.Economy.CentralBank.DeficitInflation : 0) -
                         (player.InterestRate - GrandStrategy.Sim.Economy.CentralBank.NeutralRate);
            result["target"] = Math.Max(0, Math.Min(40, target));
            result["high"] = GrandStrategy.Sim.Economy.CentralBank.HighInflation;
            result["history"] = player.InflationHistory;
            result["treasury"] = player.Treasury;
            result["stability"] = player.Stability;
            return result;
        }

        /// <summary>The press: every story trending in the country, the state that raised it, and the two answers
        /// the government has. Nothing here is invented: each story is read off a number the simulation keeps.</summary>
        private Dictionary<string, object> PressPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "press";
            // read the stories off the state as it is now, not as it was at the last monthly tick
            GrandStrategy.Sim.Politics.PressSystem.Recompute(world, player);
            List<GrandStrategy.Sim.Politics.PressItem> stories = GrandStrategy.Sim.Politics.PressSystem.For(world, player.Id);
            List<object> rows = new List<object>();
            for (int i = 0; i < stories.Count; i++)
            {
                GrandStrategy.Sim.Politics.PressItem story = stories[i];
                rows.Add(new Dictionary<string, object>
                {
                    { "kind", story.Kind },
                    { "name", GrandStrategy.Sim.Politics.PressSystem.NameArabicOf(story.Kind) },
                    { "heat", story.Heat },
                    { "why", PressReason(world, player, story.Kind) },
                    { "stabilityCost", GrandStrategy.Sim.Politics.PressSystem.MonthlyStabilityLoss }
                });
            }
            result["stories"] = rows;
            result["count"] = rows.Count;
            result["addressCost"] = GrandStrategy.Sim.Politics.PressSystem.AddressCost;
            result["addressGain"] = GrandStrategy.Sim.Politics.PressSystem.AddressStability;
            result["muzzleCost"] = GrandStrategy.Sim.Politics.PressSystem.MuzzleCost;
            result["muzzleLoss"] = GrandStrategy.Sim.Politics.PressSystem.MuzzleStability;
            result["muzzles"] = player.PressMuzzles;
            result["reputation"] = Math.Round(player.ReputationScore(), 2);
            result["canAct"] = rows.Count > 0;
            result["treasury"] = player.Treasury;
            return result;
        }

        /// <summary>Why a story is running, in the player's words, from the numbers that raised it.</summary>
        private static string PressReason(WorldState world, NationState player, int kind)
        {
            if (kind == GrandStrategy.Sim.Politics.PressSystem.Prices)
                return "الضرايب " + ArabicText.Digits(player.TaxRate) + "%";
            if (kind == GrandStrategy.Sim.Politics.PressSystem.War)
                return "إجهاد الحرب " + ArabicText.Digits(player.WarExhaustion);
            if (kind == GrandStrategy.Sim.Politics.PressSystem.Unrest)
            {
                int unrest = 0, held = 0;
                for (int i = 0; i < world.Provinces.Length; i++)
                {
                    if (world.Provinces[i].Controller != player.Id) continue;
                    unrest += world.Provinces[i].Unrest;
                    held++;
                }
                return "متوسط الاضطراب " + ArabicText.Digits(held > 0 ? unrest / held : 0);
            }
            return "السمعة " + ArabicText.Digits((int)Math.Round(player.ReputationScore() * 100)) + "%";
        }

        private Dictionary<string, object> PoliticsPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "politics";
            result["government"] = GrandStrategy.Sim.World.Governments.NameOf(player.Government);
            result["governmentArabic"] = GrandStrategy.Sim.World.Governments.NameArabicOf(player.Government);
            result["electionCost"] = GrandStrategy.Sim.Politics.ElectionSystem.TurnoutCost;
            result["canCallElection"] = player.Government == GrandStrategy.Sim.World.Government.Republic;
            result["stability"] = player.Stability;
            result["exhaustion"] = player.WarExhaustion;
            result["reputation"] = Math.Round(player.ReputationScore(), 1);
            result["holdsElections"] = player.Government == GrandStrategy.Sim.World.Government.Republic;
            result["rulingParty"] = GrandStrategy.Sim.World.Parties.NameOf(player.RulingParty);
            result["rulingPartyArabic"] = GrandStrategy.Sim.World.Parties.NameArabicOf(player.RulingParty);
            result["nextElection"] = player.Government == GrandStrategy.Sim.World.Government.Republic && player.NextElectionTick != long.MaxValue
                ? GrandStrategy.Sim.Narrative.ArabicText.DateAt(player.NextElectionTick)
                : "";
            List<object> parties = new List<object>();
            for (int i = 0; i < GrandStrategy.Sim.World.Parties.Count; i++)
            {
                parties.Add(new Dictionary<string, object>
                {
                    { "name", GrandStrategy.Sim.World.Parties.NameOf(i) },
                    { "nameArabic", GrandStrategy.Sim.World.Parties.NameArabicOf(i) },
                    { "share", player.PartyShare[i] },
                    { "ruling", i == player.RulingParty }
                });
            }
            result["parties"] = parties;
            List<object> recent = new List<object>();
            for (int i = world.Events.All.Count - 1; i >= 0 && recent.Count < 6; i--)
            {
                GrandStrategy.Sim.Events.SimEvent record = world.Events.All[i];
                if (record.Actor != player.Id) continue;
                if (record.Type != GrandStrategy.Sim.Events.EventType.Strike &&
                    record.Type != GrandStrategy.Sim.Events.EventType.Coup &&
                    record.Type != GrandStrategy.Sim.Events.EventType.ElectionHeld) continue;
                string label = record.Type == GrandStrategy.Sim.Events.EventType.Strike ? "إضراب عام"
                    : record.Type == GrandStrategy.Sim.Events.EventType.Coup ? "انقلاب"
                    : "انتخابات";
                recent.Add(new Dictionary<string, object>
                {
                    { "what", label },
                    { "when", GrandStrategy.Sim.Narrative.ArabicText.DateAt(record.Tick) },
                    { "detail", record.Type == GrandStrategy.Sim.Events.EventType.ElectionHeld
                        ? GrandStrategy.Sim.World.Parties.NameArabicOf(record.ArmyId >= 0 ? record.ArmyId : 0) : "" }
                });
            }
            result["recent"] = recent;
            return result;
        }

        /// <summary>The arsenal: what the nation holds, what each kind costs and reaches, and what it could hit now.</summary>
        private Dictionary<string, object> MissilesPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "missiles";
            result["short"] = player.MissilesShort;
            result["long"] = player.MissilesLong;
            result["shortCost"] = GrandStrategy.Sim.Military.Missiles.ShortRangeCost;
            result["longCost"] = GrandStrategy.Sim.Military.Missiles.LongRangeCost;
            result["shortRange"] = GrandStrategy.Sim.Military.Missiles.ShortRangeHops;
            result["longRange"] = GrandStrategy.Sim.Military.Missiles.LongRangeHops;
            List<object> targets = new List<object>();
            if (player.MissilesShort + player.MissilesLong > 0)
            {
                int reach = player.MissilesLong > 0 ? GrandStrategy.Sim.Military.Missiles.LongRangeHops
                    : GrandStrategy.Sim.Military.Missiles.ShortRangeHops;
                for (int i = 0; i < world.Provinces.Length && targets.Count < 8; i++)
                {
                    ProvinceState province = world.Provinces[i];
                    if (province.Controller == player.Id || province.Controller == 0) continue;
                    if (!player.IsAtWarWith(province.Controller)) continue;
                    int hops = GrandStrategy.Sim.Military.Missiles.HopsFromOwnGround(_sim, player.Id, i, reach);
                    if (hops < 0 || hops > reach) continue;
                    targets.Add(new Dictionary<string, object>
                    {
                        { "province", i },
                        { "name", province.Name },
                        { "owner", world.Nation(province.Controller) != null ? world.Nation(province.Controller).Name : "" },
                        { "hops", hops }
                    });
                }
            }
            result["targets"] = targets;
            return result;
        }

        /// <summary>The most restless provinces the player holds, worst first, with what the police cost.</summary>
        private Dictionary<string, object> UnrestPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["kind"] = "unrest";
            result["cost"] = GrandStrategy.Sim.Politics.UnrestSystem.SuppressCost;
            result["amount"] = GrandStrategy.Sim.Politics.UnrestSystem.SuppressAmount;
            result["threshold"] = GrandStrategy.Sim.Politics.UnrestSystem.RiotThreshold;
            List<object> rows = new List<object>();
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != player.Id || province.Unrest <= 0) continue;
                rows.Add(new Dictionary<string, object> { { "province", i }, { "name", province.Name }, { "unrest", province.Unrest } });
            }
            rows.Sort(delegate(object a, object b)
            {
                int first = Convert.ToInt32(((Dictionary<string, object>)a)["unrest"]);
                int second = Convert.ToInt32(((Dictionary<string, object>)b)["unrest"]);
                return second.CompareTo(first);
            });
            result["rows"] = rows.Count > 8 ? rows.GetRange(0, 8) : rows;
            return result;
        }

        private Dictionary<string, object> CatchUp(int hours)
        {
            if (_sim == null) return Error("no game running");
            if (hours < 1) hours = 1;
            if (hours > 240) hours = 240;
            // One tick is one game hour, so an absence of N hours is N ticks.
            long target = _sim.World.Tick + hours;
            CatchUpReport report = CatchUpRunner.Run(_sim, target, (int)GameTime.TicksPerDay);
            List<object> items = new List<object>();
            for (int i = 0; i < report.Items.Count; i++)
            {
                CatchUpItem item = report.Items[i];
                items.Add(new Dictionary<string, object>
                {
                    { "when", item.When },
                    { "type", item.Type.ToString() }, { "text", item.Text },
                    { "actor", item.ActorName },
                    { "target", item.TargetName },
                    { "value", item.Value }
                });
            }
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "catchup" },
                { "report", new Dictionary<string, object>
                    {
                        { "title", "Away report" },
                        { "hours", hours },
                        { "fromDate", ArabicText.DateAt(report.FromTick) },
                        { "toDate", ArabicText.DateAt(report.ToTick) },
                        { "wars", report.WarsDeclared },
                        { "provinces", report.ProvincesTaken },
                        { "battles", report.BattlesFought },
                        { "treaties", report.TreatiesBroken },
                        { "defeated", report.NationsDefeated },
                        { "elapsed", report.ElapsedMilliseconds },
                        { "items", items }
                    }
                }
            };
        }

        /// <summary>The campaign log the player reads: readable lines from the real event log, newest first.
        /// It never advances the simulation, unlike the catch-up report.</summary>
        /// <summary>Turns the per-system profiler on or off and hands back what it collected.</summary>
        private static Dictionary<string, object> PerfProbeState(bool on)
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            Simulation.Profiling = on;
            Dictionary<string, object> rows = new Dictionary<string, object>();
            for (int i = 0; i < Simulation.ProfileMs.Length; i++)
                rows[Simulation.ProfileNames[i]] = Math.Round(Simulation.ProfileMs[i], 2);
            result["ok"] = true;
            result["kind"] = "perf";
            result["ms"] = rows;
            if (on)
                for (int i = 0; i < Simulation.ProfileMs.Length; i++) Simulation.ProfileMs[i] = 0;
            return result;
        }

        private Dictionary<string, object> Timeline(int category, int before)
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            var rows = new List<object>();
            var page = CampaignTimeline.Page(world, world.PlayerNation, category, before, out int next);
            foreach (SimEvent e in page)
            {
                var pair = TimelineLabel(e);
                NationState actor = world.Nation(e.Actor);
                NationState target = e.Target != 0 ? world.Nation(e.Target) : null;
                string nationsAr = actor?.NameArabic ?? "";
                string nationsEn = actor?.Name ?? "";
                if (target != null) { nationsAr += " · " + target.NameArabic; nationsEn += " · " + target.Name; }
                rows.Add(new Dictionary<string, object> {
                    { "date", ArabicText.DateAt(e.Tick) }, { "dateEnglish", GameTime.FormatIso(GameTime.DateAt(e.Tick)).Substring(0, 10) },
                    { "title", pair.Item2 }, { "titleEnglish", pair.Item1 }, { "nations", nationsAr }, { "nationsEnglish", nationsEn }
                });
            }
            return new Dictionary<string, object> { { "ok", true }, { "rows", rows }, { "next", next } };
        }

        private static (string, string) TimelineLabel(SimEvent e)
        {
            switch (e.Type)
            {
                case EventType.WarDeclared: return ("War declared", "إعلان حرب");
                case EventType.NationDefeated: return ("Nation defeated", "هزيمة دولة");
                case EventType.PeaceSigned: return ("Peace signed", "توقيع سلام");
                case EventType.TruceSigned: return ("Truce signed", "وقف إطلاق النار");
                case EventType.TradePactSigned: return ("Trade pact signed", "اتفاقية تجارة");
                case EventType.TreatyBroken: return ("Treaty broken", "نقض معاهدة");
                case EventType.AllianceFormed: return ("Alliance formed", "تشكيل تحالف");
                case EventType.AllianceBroken: return ("Alliance broken", "انفضاض تحالف");
                case EventType.CoalitionFormed: return ("Coalition formed", "تشكيل ائتلاف");
                case EventType.FactionRevolt: return ("Faction revolt", "تمرد فصيل");
                case EventType.Coup: return ("Coup", "انقلاب");
                case EventType.ElectionHeld: return ("Election", "انتخابات");
                case EventType.FocusCompleted: return ("National focus completed", "اكتمال تركيز وطني");
            }
            switch ((CommandType)e.Value)
            {
                case CommandType.SetTaxRate: return ("Taxes set", "تحديد الضرايب");
                case CommandType.SetGovernment: return ("Government changed", "تغيير الحكومة");
                case CommandType.AppointMinister: return ("Minister appointed", "تعيين وزير");
                case CommandType.ActivateFront: return ("Front activated", "تشغيل الجبهة");
                case CommandType.StartFocus: return ("National focus started", "بدء تركيز وطني");
                case CommandType.ClaimProvince: return ("Province claimed", "المطالبة بولاية");
                case CommandType.SetInterestRate: return ("Interest rate set", "تحديد سعر الفايدة");
                case CommandType.SetTariff: return ("Tariff set", "تحديد الجمارك");
                case CommandType.SetSocietySpend: return ("Social spending set", "تحديد الإنفاق الاجتماعي");
                case CommandType.SuppressUnrest: return ("Unrest suppressed", "قمع الاضطرابات");
                default: return ("Decision taken", "اتخاذ قرار");
            }
        }

        private Dictionary<string, object> Log(int limit)
        {
            if (_sim == null) return Error("no game running");
            if (limit < 1) limit = 1;
            if (limit > 200) limit = 200;
            WorldState world = _sim.World;
            long from = Math.Max(0, world.Tick - GameTime.TicksPerDay * 30);
            List<DigestLine> lines = EventProse.Digest(world, from, world.Tick, world.PlayerNation, limit);
            List<object> items = new List<object>();
            for (int i = lines.Count - 1; i >= 0; i--)
            {
                items.Add(new Dictionary<string, object>
                {
                    { "when", ArabicText.DateAt(lines[i].Tick) },
                    { "text", lines[i].Text }
                });
            }
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "log" },
                { "items", items }
            };
        }

        private Dictionary<string, object> Book()
        {
            if (_sim == null) return Error("no game running");
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "book" },
                { "text", CampaignBook.Build(_sim.World, _sim.World.PlayerNation) }
            };
        }

        private Dictionary<string, object> Score()
        {
            if (_sim == null) return Error("no game running");
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            List<object> rows = new List<object>();
            if (player != null)
            {
                rows.Add(Row("Provinces", ArabicText.Digits(world.CountProvincesOf(player.Id))));
                rows.Add(Row("Treasury", ArabicText.Digits(player.Treasury)));
                rows.Add(Row("Manpower", ArabicText.Digits(player.Manpower)));
                rows.Add(Row("Reputation", ArabicText.Digits((int)Math.Round(player.ReputationScore() * 100)) + "%"));
                rows.Add(Row("Wars declared", ArabicText.Digits(player.WarsDeclared)));
                rows.Add(Row("Provinces taken", ArabicText.Digits(player.ProvincesTaken)));
                rows.Add(Row("Treaties broken", ArabicText.Digits(player.TreatyBreaks)));
            }
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "score" },
                { "rows", rows },
                { "title", "Campaign score" }
            };
        }

        private Dictionary<string, object> Memory(int provinceId)
        {
            if (_sim == null) return Error("no game running");
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "memory" },
                { "title", "Province memory" },
                { "lines", MemoryLines(provinceId) }
            };
        }

        private List<object> MemoryLines(int provinceId)
        {
            List<object> lines = new List<object>();
            if (_sim == null || provinceId < 0) return lines;
            List<ProvinceHistoryLine> history = ProvinceMemoryService.History(_sim.World, provinceId);
            for (int i = 0; i < history.Count; i++) lines.Add(history[i].Text);
            return lines;
        }

        // ------------------------------------------------------------------ save

        private Dictionary<string, object> SaveGame()
        {
            if (_sim == null) return Error("no game running");
            _lastSave = _sim.Save();
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "save" },
                { "bytes", _lastSave.Length },
                { "base64", Convert.ToBase64String(_lastSave) },
                { "message", "Campaign saved" }
            };
        }

        /// <summary>A save written before provinces carried their names still has to read as places, not numbers.</summary>
        private void FillProvinceNames(WorldState world)
        {
            for (int i = 0; i < world.Provinces.Length && i < _map.ProvinceCount; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (!string.IsNullOrEmpty(province.Name)) continue;
                ProvinceDefinition definition = _map.Provinces[i];
                province.Name = string.IsNullOrEmpty(definition.Name) ? definition.Name : definition.Name;
            }
        }

        private Dictionary<string, object> LoadGame()
        {
            if (_sim == null || _lastSave == null) return Error("No saved campaign");
            _sim = Simulation.Load(_lastSave, _map, _config);
            FillProvinceNames(_sim.World);
            return StateResponse();
        }

        /// <summary>Loads a save handed in by the host (the phone's app files), so a restart can resume.</summary>
        public bool LoadFrom(byte[] bytes)
        {
            if (bytes == null || bytes.Length == 0) return false;
            try
            {
                _sim = Simulation.Load(bytes, _map, _config);
                FillProvinceNames(_sim.World);
                _lastSave = bytes;
                return true;
            }
            catch
            {
                return false;
            }
        }

        // ------------------------------------------------------------------ helpers

        private static string EffectText(BuildingSpec spec)
        {
            // the effect line is written in Arabic where the numbers live, so the screen never translates it
            List<string> parts = new List<string>();
            if (spec.Movement > 0) parts.Add("سرعة الجيش +" + Percent(spec.Movement));
            if (spec.Defense > 0) parts.Add("التحصين +" + ArabicText.Digits(spec.Defense));
            if (spec.Food > 0) parts.Add("الغذاء +" + Percent(spec.Food));
            if (spec.Water > 0) parts.Add("المية +" + Percent(spec.Water));
            if (spec.Goods > 0) parts.Add("البضائع +" + Percent(spec.Goods));
            if (spec.Weapons > 0) parts.Add("السلاح +" + Percent(spec.Weapons));
            if (spec.Trade > 0) parts.Add("التجارة +" + Percent(spec.Trade));
            if (spec.Tax > 0) parts.Add("الضرايب +" + Percent(spec.Tax));
            return parts.Count == 0 ? "—" : string.Join(" · ", parts.ToArray());
        }

        private static string Percent(double value)
        {
            return ArabicText.Digits((int)Math.Round(value * 100)) + "%";
        }

        private static Dictionary<string, object> Action(string id, string label, bool enabled, string hint)
        {
            return new Dictionary<string, object>
            {
                { "id", id }, { "label", label }, { "enabled", enabled }, { "hint", hint ?? "" }
            };
        }

        private static Dictionary<string, object> Row(string label, string value)
        {
            return new Dictionary<string, object> { { "label", label }, { "value", value } };
        }

        private static Dictionary<string, object> Error(string message)
        {
            return new Dictionary<string, object> { { "ok", false }, { "error", message } };
        }

        private string Color(NationDefinition nation)
        {
            return "#" + nation.Red.ToString("x2") + nation.Green.ToString("x2") + nation.Blue.ToString("x2");
        }

        private byte NationByTag(string tag)
        {
            if (string.IsNullOrEmpty(tag)) return 0;
            for (int i = 0; i < _map.Nations.Length; i++)
            {
                if (string.Equals(_map.Nations[i].Tag, tag, StringComparison.OrdinalIgnoreCase)) return _map.Nations[i].Id;
            }
            return 0;
        }




        /// <summary>The member whose flag stands for the bloc: the one holding the most ground.</summary>
        private static string StrongestMemberTag(WorldState world, Alliance bloc)
        {
            byte best = 0;
            int bestProvinces = -1;
            for (int i = 0; i < bloc.Members.Count; i++)
            {
                int provinces = world.CountControlledBy(bloc.Members[i]);
                if (provinces <= bestProvinces) continue;
                bestProvinces = provinces;
                best = bloc.Members[i];
            }
            NationState nation = world.Nation(best);
            return nation == null ? "" : nation.Tag;
        }



        /// <summary>What you owe, what you are owed, and what the market would charge you today.</summary>
        /// <summary>
        /// The military block: every army the player fields with what it is worth right now, plus the counts of
        /// the other two services. Read from the world, never from the screen.
        /// </summary>
        private Dictionary<string, object> ArmiesPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            List<object> rows = new List<object>();
            int totalStrength = 0, tanks = 0, planes = 0, morale = 0, supply = 0;
            for (int i = 0; i < world.Armies.Count; i++)
            {
                Army army = world.Armies[i];
                if (army.Nation != player.Id) continue;
                totalStrength += army.Strength;
                tanks += army.Tanks;
                planes += army.Planes;
                morale += army.Morale;
                supply += army.Supply;
                rows.Add(new Dictionary<string, object>
                {
                    { "id", army.Id },
                    { "place", world.Provinces[army.ProvinceId].Name },
                    { "strength", army.Strength },
                    { "morale", army.Morale },
                    { "supply", army.Supply },
                    { "tanks", army.Tanks },
                    { "planes", army.Planes },
                    { "moving", army.IsMoving },
                    { "target", army.MoveTarget >= 0 ? world.Provinces[army.MoveTarget].Name : "" }
                });
            }
            int count = rows.Count;
            result["armies"] = rows;
            result["count"] = count;
            result["strength"] = totalStrength;
            result["tanks"] = tanks;
            result["planes"] = planes;
            result["morale"] = count > 0 ? morale / count : 0;
            result["supply"] = count > 0 ? supply / count : 0;
            result["manpower"] = player.Manpower;
            result["fleets"] = GrandStrategy.Sim.Military.NavySystem.Of(world, player.Id).Count;
            int ships = 0;
            List<GrandStrategy.Sim.Military.Fleet> mine = GrandStrategy.Sim.Military.NavySystem.Of(world, player.Id);
            for (int i = 0; i < mine.Count; i++) ships += mine[i].Ships;
            result["ships"] = ships;
            int wings = 0, aircraft = 0;
            for (int i = 0; i < world.AirWings.Count; i++)
                if (world.AirWings[i].Nation == player.Id) { wings++; aircraft += world.AirWings[i].Planes; }
            result["wings"] = wings;
            result["aircraft"] = aircraft;
            // the generals: who they are, how loyal they are, and which army each one holds
            List<object> generals = new List<object>();
            for (int i = 0; i < world.Generals.Count; i++)
            {
                GrandStrategy.Sim.World.General general = world.Generals[i];
                if (general.Nation != player.Id) continue;
                int heldArmy = -1;
                for (int a = 0; a < world.Armies.Count; a++)
                    if (world.Armies[a].GeneralId == general.Id) { heldArmy = world.Armies[a].Id; break; }
                generals.Add(new Dictionary<string, object>
                {
                    { "id", general.Id },
                    { "name", general.NameKey },
                    { "skill", general.Skill },
                    { "loyalty", general.Loyalty },
                    { "battles", general.Battles },
                    { "refused", general.Refused },
                    { "army", heldArmy }
                });
            }
            result["generals"] = generals;
            result["missilesShort"] = player.MissilesShort;
            result["missilesLong"] = player.MissilesLong;
            result["missileShortCost"] = GrandStrategy.Sim.Military.Missiles.ShortRangeCost;
            result["missileLongCost"] = GrandStrategy.Sim.Military.Missiles.LongRangeCost;
            return result;
        }

        /// <summary>
        /// The provinces block: the ground the player actually holds, richest first, with population, wealth,
        /// unrest and supply. Capped so the panel stays a panel.
        /// </summary>
        private Dictionary<string, object> ProvincesPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            List<KeyValuePair<int, int>> byWealth = new List<KeyValuePair<int, int>>();
            long population = 0;
            int held = 0, unrest = 0, supply = 0;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (province.Controller != player.Id) continue;
                held++;
                population += province.Population;
                unrest += province.Unrest;
                supply += province.SupplyLevel;
                byWealth.Add(new KeyValuePair<int, int>(province.Wealth, i));
            }
            byWealth.Sort((a, b) => a.Key != b.Key ? b.Key.CompareTo(a.Key) : a.Value.CompareTo(b.Value));
            List<object> rows = new List<object>();
            for (int i = 0; i < byWealth.Count && i < 60; i++)
            {
                ProvinceState province = world.Provinces[byWealth[i].Value];
                rows.Add(new Dictionary<string, object>
                {
                    { "id", province.Id },
                    { "name", province.Name },
                    { "population", province.Population },
                    { "wealth", province.Wealth },
                    { "unrest", province.Unrest },
                    { "supply", province.SupplyLevel },
                    { "building", province.Building == 0 ? "" : GrandStrategy.Sim.Economy.Buildings.NameOf((GrandStrategy.Sim.Economy.BuildingKind)province.Building) },
                    { "growth", province.GrowthPermille },
                    { "buildProgress", province.BuildProgress }
                });
            }
            result["provinces"] = rows;
            result["held"] = held;
            // the ids we hold, not only how many: a client that only gets a count cannot tell an own province
            // from a foreign one, which is exactly what the map tap needs to know
            List<object> heldIds = new List<object>();
            for (int i = 0; i < world.Provinces.Length; i++)
                if (world.Provinces[i].Controller == player.Id) heldIds.Add(i);
            result["heldIds"] = heldIds;
            result["population"] = population;
            result["unrest"] = held > 0 ? unrest / held : 0;
            result["supply"] = held > 0 ? supply / held : 0;
            result["capital"] = player.CapitalProvince;
            return result;
        }

        /// <summary>
        /// The research sheet: every technology with its cost, what it needs first, what it gives, and where the
        /// nation's own project stands. Nothing here is invented on the screen: the state comes from the nation.
        /// </summary>
        private Dictionary<string, object> ResearchPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["points"] = ResearchSystem.PointsPerMonth(world, player.Id);
            result["current"] = player.ResearchTech;
            result["progress"] = player.ResearchProgress;
            TechDefinition running = Techs.Get(player.ResearchTech);
            result["currentName"] = running != null ? running.Name : "";
            result["currentNameArabic"] = running != null ? (running.NameArabic ?? running.Name) : "";
            result["currentCost"] = running != null ? running.Cost : 0;

            List<object> rows = new List<object>();
            for (int i = 0; i < Techs.All.Length; i++)
            {
                TechDefinition tech = Techs.All[i];
                TechDefinition required = Techs.Get(tech.Requires);
                bool done = ResearchSystem.Has(player, tech.Id);
                rows.Add(new Dictionary<string, object>
                {
                    { "id", tech.Id },
                    { "name", tech.Name },
                    { "nameArabic", tech.NameArabic ?? tech.Name },
                    { "effectArabic", tech.EffectArabic ?? tech.Effect },
                    { "categoryArabic", tech.CategoryArabic ?? tech.Category },
                    { "short", tech.Short },
                    { "progress", player.ResearchTech == tech.Id ? player.ResearchProgress : (done ? tech.Cost : 0) },
                    { "category", tech.Category },
                    { "cost", tech.Cost },
                    { "effect", tech.Effect },
                    { "done", done },
                    { "running", player.ResearchTech == tech.Id },
                    { "available", !done && ResearchSystem.CanStart(player, tech) },
                    { "needs", required != null ? required.Name : "" },
                    { "needsArabic", required != null ? (required.NameArabic ?? required.Name) : "" }
                });
            }
            result["techs"] = rows;
            return result;
        }

        /// <summary>
        /// The air sheet: your wings and their runways, the mission each one flies, and where a new wing could
        /// be formed. A wing needs an air base you own, which is why this screen names the base it flies from.
        /// </summary>
        private Dictionary<string, object> AirPanel(int provinceId)
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["buildCost"] = AirSystem.PlaneCost * AirSystem.PlanesPerBuild;
            result["planesPerBuild"] = AirSystem.PlanesPerBuild;
            result["combatPercent"] = AirSystem.CombatPercent;
            result["supplyCut"] = AirSystem.InterdictionSupplyCut;
            result["reach"] = AirSystem.ReachHops;
            int runways = 0;
            for (int i = 0; i < world.Bases.Count; i++)
                if (world.Bases[i].Owner == player.Id && world.Bases[i].Kind == BaseKind.Air) runways++;
            result["airbases"] = runways;

            List<object> wings = new List<object>();
            for (int i = 0; i < world.AirWings.Count; i++)
            {
                AirWing wing = world.AirWings[i];
                if (wing.Nation != player.Id) continue;
                MilitaryBase runway = BaseSystem.At(world, wing.ProvinceId);
                wings.Add(new Dictionary<string, object>
                {
                    { "id", wing.Id },
                    { "place", world.Provinces[wing.ProvinceId].Name },
                    { "planes", wing.Planes },
                    { "mission", AirMission.Name(wing.Mission) },
                    { "base", runway != null ? runway.Name : "" }
                });
            }
            result["wings"] = wings;

            if (provinceId >= 0 && provinceId < world.Provinces.Length)
            {
                result["place"] = world.Provinces[provinceId].Name;
                result["runway"] = AirSystem.HasRunway(world, provinceId, player.Id);
                result["affordable"] = player.Treasury >= AirSystem.PlaneCost * AirSystem.PlanesPerBuild;
                AirWing here = null;
                for (int i = 0; i < world.AirWings.Count; i++)
                    if (world.AirWings[i].ProvinceId == provinceId && world.AirWings[i].Nation == player.Id) here = world.AirWings[i];
                if (here != null) result["wingHere"] = here.Id;
            }
            return result;
        }

        /// <summary>
        /// The navy sheet: your fleets, what each one is doing, who is blockading whom, and where a new fleet
        /// could be laid down. Numbers come from the simulation, never from the screen.
        /// </summary>
        private Dictionary<string, object> FleetsPanel(int provinceId)
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["buildCost"] = NavySystem.ShipCost * NavySystem.ShipsPerBuild;
            result["shipsPerBuild"] = NavySystem.ShipsPerBuild;
            result["blockade"] = Math.Round((1.0 - NavySystem.BlockadeMultiplier(world, player.Id)) * 100.0, 1);
            result["seaControl"] = NavySystem.Of(world, player.Id).Count;
            // an empty navy screen has to say what stands between the player and a fleet, in the game's own numbers
            int navalBases = 0, coastalHeld = 0;
            for (int i = 0; i < world.Bases.Count; i++)
                if (world.Bases[i].Owner == player.Id && world.Bases[i].Kind == BaseKind.Naval) navalBases++;
            for (int i = 0; i < world.Provinces.Length; i++)
            {
                if (world.Provinces[i].Controller != player.Id) continue;
                if (_sim.Map != null && i < _sim.Map.Provinces.Length && _sim.Map.Provinces[i].IsCoastal) coastalHeld++;
            }
            result["navalBases"] = navalBases;
            result["coastalHeld"] = coastalHeld;

            List<object> mine = new List<object>();
            for (int i = 0; i < world.Fleets.Count; i++)
            {
                Fleet fleet = world.Fleets[i];
                if (fleet.Nation != player.Id) continue;
                mine.Add(new Dictionary<string, object>
                {
                    { "id", fleet.Id },
                    { "province", fleet.ProvinceId },
                    { "place", world.Provinces[fleet.ProvinceId].Name },
                    { "ships", fleet.Ships },
                    { "strength", fleet.Strength },
                    { "mission", FleetMission.Name(fleet.Mission) },
                    { "moving", fleet.IsMoving },
                    { "target", fleet.MoveTarget >= 0 ? world.Provinces[fleet.MoveTarget].Name : "" }
                });
            }
            result["fleets"] = mine;

            List<object> targets = new List<object>();
            if (provinceId >= 0 && provinceId < world.Provinces.Length)
            {
                List<int> reach = NavySystem.Reachable(_sim, provinceId);
                for (int i = 0; i < reach.Count && targets.Count < 8; i++)
                    targets.Add(new Dictionary<string, object>
                    {
                        { "province", reach[i] },
                        { "place", world.Provinces[reach[i]].Name }
                    });
                result["coastal"] = _sim.Map.Provinces[provinceId].IsCoastal;
                result["mine"] = world.Provinces[provinceId].Controller == player.Id;
            }
            result["targets"] = targets;

            List<object> blockading = new List<object>();
            for (int i = 0; i < world.Fleets.Count; i++)
            {
                Fleet fleet = world.Fleets[i];
                if (fleet.Nation == player.Id || fleet.Mission != FleetMission.Blockade) continue;
                if (!player.IsAtWarWith(fleet.Nation)) continue;
                if (world.Provinces[fleet.ProvinceId].Controller != player.Id) continue;
                NationState holder = world.Nation(fleet.Nation);
                blockading.Add(new Dictionary<string, object>
                {
                    { "place", world.Provinces[fleet.ProvinceId].Name },
                    { "nation", holder != null ? holder.Name : "" }
                });
            }
            result["blockaders"] = blockading;
            return result;
        }

        /// <summary>
        /// The base sheet: what stands in this province, what it would cost to build here, who to ask when the
        /// ground is not ours, and every base we already hold.
        /// </summary>
        private Dictionary<string, object> BasesPanel(int provinceId)
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            result["ok"] = true;
            result["province"] = provinceId;
            result["buildCost"] = BaseSystem.BuildCost;
            result["requestCost"] = BaseSystem.RequestCost;
            result["airPercent"] = BaseSystem.AirSupportPercent;
            result["airHops"] = BaseSystem.AirSupportHops;

            if (provinceId >= 0 && provinceId < world.Provinces.Length)
            {
                ProvinceState province = world.Provinces[provinceId];
                NationState owner = world.Nation(province.Owner);
                MilitaryBase standing = BaseSystem.At(world, provinceId);
                result["place"] = province.Name;
                result["ownerTag"] = owner != null ? owner.Tag : "";
                result["ownerName"] = owner != null ? owner.Name : "";
                result["canBuild"] = BaseSystem.CanBuildOn(world, player.Id, provinceId) && standing == null;
                result["canAsk"] = owner != null && owner.Id != player.Id && standing == null;
                result["affordable"] = player.Treasury >= BaseSystem.BuildCost;
                if (standing != null)
                {
                    result["standing"] = new Dictionary<string, object>
                    {
                        { "name", standing.Name },
                        { "kind", BaseKind.Name(standing.Kind) },
                        { "owner", world.Nation(standing.Owner) != null ? world.Nation(standing.Owner).Name : "" },
                        { "host", world.Nation(standing.Host) != null ? world.Nation(standing.Host).Name : "" },
                        { "mine", standing.Owner == player.Id },
                        { "expel", standing.Host == player.Id && standing.Owner != player.Id }
                    };
                }
            }

            List<object> kinds = new List<object>();
            for (byte kind = BaseKind.Army; kind <= BaseKind.Air; kind++)
                kinds.Add(new Dictionary<string, object> { { "kind", kind }, { "name", BaseKind.Name(kind) } });
            result["kinds"] = kinds;

            List<object> held = new List<object>();
            for (int i = 0; i < world.Bases.Count; i++)
            {
                MilitaryBase b = world.Bases[i];
                if (b.Owner != player.Id && b.Host != player.Id) continue;
                held.Add(new Dictionary<string, object>
                {
                    { "province", b.ProvinceId },
                    { "name", b.Name },
                    { "kind", BaseKind.Name(b.Kind) },
                    { "mine", b.Owner == player.Id },
                    { "hostName", world.Nation(b.Host) != null ? world.Nation(b.Host).Name : "" },
                    { "ownerName", world.Nation(b.Owner) != null ? world.Nation(b.Owner).Name : "" }
                });
            }
            result["held"] = held;
            return result;
        }

        private Dictionary<string, object> DebtPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            List<object> mine = new List<object>(), theirs = new List<object>();
            long owed = 0, lent = 0;
            for (int i = 0; i < world.Loans.Count; i++)
            {
                Loan loan = world.Loans[i];
                if (loan.Borrower == player.Id)
                {
                    owed += loan.Outstanding;
                    mine.Add(LoanRow(world, loan, loan.Lender == 0 ? "the IMF" : world.Nation(loan.Lender).Name));
                }
                else if (loan.Lender == player.Id)
                {
                    lent += loan.Outstanding;
                    theirs.Add(LoanRow(world, loan, world.Nation(loan.Borrower).Name));
                }
            }
            Organization fund = world.Organization("IMF");
            result["ok"] = true;
            result["owed"] = owed;
            result["lent"] = lent;
            result["rate"] = DebtSystem.OfferedRate(world, player.Id);
            result["imfMember"] = fund != null && fund.Contains(player.Id);
            result["imfFloor"] = DebtSystem.ImfTaxFloor;
            result["myLoans"] = mine;
            result["theirLoans"] = theirs;
            List<object> offers = new List<object>();
            for (int i = 1; i < world.Nations.Length && offers.Count < 8; i++)
            {
                NationState other = world.Nations[i];
                if (other == null || other.IsDefeated || other.Id == player.Id) continue;
                if (other.IsAtWarWith(player.Id)) continue;
                if (world.CountControlledBy(other.Id) <= 0) continue;
                if (other.Treasury < 50) continue;
                offers.Add(new Dictionary<string, object>
                {
                    { "tag", other.Tag },
                    { "name", other.Name },
                    { "rate", DebtSystem.OfferedRate(world, other.Id) }
                });
            }
            result["borrowers"] = offers;
            return result;
        }

        private static Dictionary<string, object> LoanRow(WorldState world, Loan loan, string counterparty)
        {
            return new Dictionary<string, object>
            {
                { "id", loan.Id },
                { "who", counterparty },
                { "principal", loan.Principal },
                { "outstanding", loan.Outstanding },
                { "rate", loan.RatePermille },
                { "payment", loan.MonthlyPayment },
                { "missed", loan.MissedPayments },
                { "defaulted", loan.Defaulted },
                { "imf", loan.IsImf },
                { "conditions", loan.ConditionBreaches }
            };
        }

        /// <summary>The international bodies, with what each one is worth to this player and where they stand in it.</summary>
        private Dictionary<string, object> OrganizationPanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            List<object> rows = new List<object>();
            for (int i = 0; i < world.Organizations.Count; i++)
            {
                Organization organization = world.Organizations[i];
                List<object> members = new List<object>();
                for (int m = 0; m < organization.Members.Count; m++)
                {
                    NationState member = world.Nation(organization.Members[m]);
                    if (member == null) continue;
                    members.Add(new Dictionary<string, object>
                    {
                        { "tag", member.Tag },
                        { "name", member.Name },
                        { "nameArabic", member.NameArabic ?? member.Name },
                        { "suspended", organization.IsSuspended(member.Id) },
                        { "sanctioned", organization.Sanctioned.Contains(member.Id) }
                    });
                }
                bool member2 = player != null && organization.Contains(player.Id);
                rows.Add(new Dictionary<string, object>
                {
                    { "id", organization.Id },
                    { "name", organization.NameArabic },
                    { "kind", organization.Kind },
                    { "founded", organization.FoundedNote },
                    { "count", organization.Members.Count },
                    { "tradeBonus", organization.TradeBonus },
                    { "stability", organization.StabilityBonus },
                    { "member", member2 },
                    { "suspended", player != null && organization.IsSuspended(player.Id) },
                    { "sanctioned", player != null && organization.Sanctioned.Contains(player.Id) },
                    { "members", members }
                });
            }
            result["ok"] = true;
            result["rows"] = rows;
            result["sanctioned"] = player != null && world.IsSanctioned(player.Id);
            result["incomeMultiplier"] = player == null ? 1.0 : OrganizationSystem.IncomeMultiplier(world, player.Id);
            return result;
        }

        /// <summary>The alliance screen: your bloc's mark, its level and power, every member with what it brings,
        /// and the neighbours close enough to be asked in.</summary>
        private Dictionary<string, object> AlliancePanel()
        {
            Dictionary<string, object> result = new Dictionary<string, object>();
            if (_sim == null) { result["ok"] = false; return result; }
            WorldState world = _sim.World;
            NationState player = world.Nation(world.PlayerNation);
            Alliance bloc = world.AllianceOf(world.PlayerNation);
            result["ok"] = true;
            if (player == null || bloc == null)
            {
                result["has"] = false;
                return result;
            }
            int power = Alliances.Power(world, bloc);
            result["has"] = true;
            result["name"] = bloc.NameArabic;
            result["emblem"] = bloc.Emblem;
            result["emblemTag"] = string.IsNullOrEmpty(bloc.LeadTag) ? StrongestMemberTag(world, bloc) : bloc.LeadTag;
            result["power"] = power;
            result["level"] = Alliances.Level(power);
            result["inviteCost"] = GrandStrategy.Sim.Diplomacy.DiplomacySystem.AllianceInviteCost;

            List<object> members = new List<object>();
            for (int i = 0; i < bloc.Members.Count; i++)
            {
                NationState member = world.Nation(bloc.Members[i]);
                if (member == null) continue;
                int strength = 0;
                List<Army> armies = world.ArmiesOf(member.Id);
                for (int a = 0; a < armies.Count; a++) strength += armies[a].Strength;
                members.Add(new Dictionary<string, object>
                {
                    { "tag", member.Tag },
                    { "name", member.Name },
                    { "provinces", world.CountControlledBy(member.Id) },
                    { "strength", strength },
                    { "mine", member.Id == player.Id },
                    { "atWar", member.AtWarWith.Count > 0 }
                });
            }
            result["members"] = members;

            List<object> candidates = new List<object>();
            for (int i = 1; i < world.Nations.Length; i++)
            {
                NationState other = world.Nations[i];
                if (other == null || other.IsDefeated || other.Id == player.Id) continue;
                if (bloc.Contains(other.Id) || world.AllianceOf(other.Id) != null) continue;
                if (player.IsAtWarWith(other.Id)) continue;
                int provinces = world.CountControlledBy(other.Id);
                if (provinces <= 0) continue;
                if (other.Grievances[player.Id] > 60) continue;
                candidates.Add(new Dictionary<string, object>
                {
                    { "tag", other.Tag },
                    { "name", other.Name },
                    { "provinces", provinces },
                    { "grievance", other.Grievances[player.Id] },
                    { "affordable", player.Treasury >= DiplomacySystem.AllianceInviteCost }
                });
            }
            candidates.Sort((a, b) => ((int)((Dictionary<string, object>)b)["provinces"])
                .CompareTo((int)((Dictionary<string, object>)a)["provinces"]));
            if (candidates.Count > 12) candidates = candidates.GetRange(0, 12);
            result["candidates"] = candidates;
            return result;
        }

        /// <summary>The brush as a set: the selection becomes exactly the provinces painted, whatever it held
        /// before, through the same commands a tap uses.</summary>
        private Dictionary<string, object> SelectSet(string ids)
        {
            Command(CommandType.ClearSelection, 0, -1);
            if (!string.IsNullOrEmpty(ids))
            {
                string[] parts = ids.Split(',');
                for (int i = 0; i < parts.Length; i++)
                {
                    int id;
                    if (!int.TryParse(parts[i].Trim(), out id)) continue;
                    Command(CommandType.ToggleSelectProvince, 0, id);
                }
            }
            return StateResponse();
        }

        /// <summary>The brush gesture: every province painted in one drag goes into the selection through the same
        /// command the single tap uses, so the batch order that follows is an engine order, not a screen tally.</summary>
        private Dictionary<string, object> SelectBrush(string ids)
        {
            if (!string.IsNullOrEmpty(ids))
            {
                string[] parts = ids.Split(',');
                for (int i = 0; i < parts.Length; i++)
                {
                    int id;
                    if (!int.TryParse(parts[i].Trim(), out id)) continue;
                    Command(CommandType.ToggleSelectProvince, 0, id);
                }
            }
            return StateResponse();
        }

        private static Dictionary<string, object> ParseArgs(string json)
        {
            Dictionary<string, object> result = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);
            if (string.IsNullOrEmpty(json)) return result;
            try
            {
                using (JsonDocument document = JsonDocument.Parse(json))
                {
                    if (document.RootElement.ValueKind != JsonValueKind.Object) return result;
                    foreach (JsonProperty property in document.RootElement.EnumerateObject())
                    {
                        switch (property.Value.ValueKind)
                        {
                            case JsonValueKind.Number: result[property.Name] = property.Value.GetInt32(); break;
                            case JsonValueKind.String: result[property.Name] = property.Value.GetString(); break;
                            case JsonValueKind.Array:
                                {
                                    System.Text.StringBuilder joined = new System.Text.StringBuilder();
                                    foreach (JsonElement item in property.Value.EnumerateArray())
                                    {
                                        if (joined.Length > 0) joined.Append(',');
                                        joined.Append(item.ToString());
                                    }
                                    result[property.Name] = joined.ToString();
                                    break;
                                }
                            case JsonValueKind.True: result[property.Name] = true; break;
                            case JsonValueKind.False: result[property.Name] = false; break;
                        }
                    }
                }
            }
            catch
            {
                // a malformed argument object is treated as no arguments
            }
            return result;
        }

        private static int Int(Dictionary<string, object> args, string name, int fallback)
        {
            object value;
            if (!args.TryGetValue(name, out value) || value == null) return fallback;
            if (value is int) return (int)value;
            int parsed;
            if (value is string && int.TryParse((string)value, out parsed)) return parsed;
            return fallback;
        }

        private static string Str(Dictionary<string, object> args, string name)
        {
            object value;
            if (!args.TryGetValue(name, out value) || value == null) return "";
            return value.ToString();
        }

        private static string Json(object payload)
        {
            return JsonSerializer.Serialize(payload, Options);
        }
    }
}
