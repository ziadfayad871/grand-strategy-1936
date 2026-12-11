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
using GrandStrategy.Sim.Diplomacy;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Narrative;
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
                case "newgame": return Json(NewGame(Str(args, "tag"), Bool(args, "cheats")));
                case "state": return Json(StateResponse());
                case "tick": return Json(Tick(Int(args, "ticks", 1)));
                case "speed": return Json(SetSpeed(Int(args, "speed", 2)));
                case "pause": return Json(SetPaused(true));
                case "resume": return Json(SetPaused(false));
                case "selectprovince": return Json(ProvincePanel(Int(args, "id", -1)));
                case "selectarmy": return Json(ArmyPanel(Int(args, "id", -1)));
                case "move": return Json(Command(CommandType.MoveArmy, 0, Int(args, "province", -1), Int(args, "army", -1)));
                case "recruit": return Json(Command(CommandType.RecruitArmy, 0, Int(args, "province", -1)));
                case "war": return Json(Command(CommandType.DeclareWar, NationByTag(Str(args, "tag")), -1));
                case "peace": return Json(Command(CommandType.OfferPeace, NationByTag(Str(args, "tag")), -1));
                case "alliance": return Json(Command(CommandType.ProposeAlliance, NationByTag(Str(args, "tag")), -1));
                case "spy": return Json(Command(CommandType.RunSpyMission, NationByTag(Str(args, "tag")), -1, -1, Int(args, "budget", 50)));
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
                case "cheat": return Json(Command(CommandType.ApplyCheat, 0, -1, -1, Int(args, "which", 0), Int(args, "value", 0)));
                case "peacetribute": return Json(Command(CommandType.OfferPeace, NationByTag(Str(args, "tag")), -1, -1, (int)GrandStrategy.Sim.Diplomacy.PeaceTerm.Tribute, Int(args, "amount", 100)));
                case "peacecede": return Json(Command(CommandType.OfferPeace, NationByTag(Str(args, "tag")), Int(args, "province", -1), -1, (int)GrandStrategy.Sim.Diplomacy.PeaceTerm.CedeProvince));
                case "refusesubmission": return Json(Command(CommandType.RefuseSubmission, 0, -1));
                case "why": return Json(WhyPanel());
                case "diplomacy": return Json(DiplomacyPanel());
                case "catchup": return Json(CatchUp(Int(args, "hours", 9)));
                case "book": return Json(Book());
                case "log": return Json(Log(Int(args, "limit", 40)));
                case "score": return Json(Score());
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

        private Dictionary<string, object> NewGame(string tag, bool cheats)
        {
            byte nation = NationByTag(tag);
            if (nation == 0) return Error("no such nation: " + tag);
            ulong seed = 1936UL;
            if (int.TryParse((_map.Era ?? "").Trim(), out int year)) seed = (ulong)year;
            _sim = Simulation.CreateNew(_map, seed, _config, nation);
            _sim.World.Paused = true;
            _sim.World.CheatsEnabled = cheats;
            return StateResponse();
        }

        // ------------------------------------------------------------------ state

        private Dictionary<string, object> StateResponse()
        {
            if (_sim == null) return Error("no game running");
            return new Dictionary<string, object> { { "ok", true }, { "kind", "state" }, { "state", StatePayload() } };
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
                armies.Add(new Dictionary<string, object>
                {
                    { "tanks", army.Tanks },
                    { "planes", army.Planes },
                    { "id", army.Id },
                    { "nation", army.Nation },
                    { "tag", owner != null ? owner.Tag : "" },
                    { "province", army.ProvinceId },
                    { "strength", army.Strength },
                    { "morale", army.Morale },
                    { "moveTarget", army.MoveTarget },
                    { "progress", army.MoveProgress },
                    { "mine", army.Nation == world.PlayerNation }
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
                { "foreignArmies", foreign },
                { "atWar", atWar },
                { "allies", allies },
                { "relations", relations },
                { "selection", SelectionPayload(world) },
                { "cheatsEnabled", world.CheatsEnabled },
                { "cheats", CheatRows() },
                { "player", player == null ? null : new Dictionary<string, object>
                    {
                        { "tag", player.Tag },
                        { "name", player.Name },
                        { "nameArabic", player.NameArabic },
                        { "treasury", player.Treasury },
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
                { "period", "شهرياً" },
                { "periodShort", "/شهر" },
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
                case CommandOutcome.RejectedInvalidActor: return "الأمر مش من دولتك";
                case CommandOutcome.RejectedInvalidTarget: return "الهدف مش موجود";
                case CommandOutcome.RejectedNotAllowed: return "الأمر مش مسموح دلوقتي";
                case CommandOutcome.RejectedNoSuchArmy: return "مفيش جيش بالرقم ده";
                case CommandOutcome.RejectedNoSupply: return "الجيش مش قادر يتحرك: مفيش إمداد";
                case CommandOutcome.RejectedInsufficientFunds: return "الخزينة مش كفاية";
                case CommandOutcome.RejectedAtWar: return "انت في حرب بالفعل";
                case CommandOutcome.RejectedNotAtWar: return "انت مش في حرب معاهم";
                default: return "الأمر ما اتنفذش";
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
                "المالك: " + (owner != null ? owner.NameArabic : "محايد"),
                "السيطرة: " + (controller != null ? controller.NameArabic : "محايد"),
                "سكان " + ArabicText.Digits(province.Population) + " ألف" + "   ·   " + "ثروة " + ArabicText.Digits(province.Wealth),
                "تحصين " + ArabicText.Digits(province.Fortification) + "/١٠" + "   ·   " + "إمداد " + ArabicText.Digits(province.SupplyLevel),
                "قلاقل " + ArabicText.Digits(province.Unrest) + "/١٠٠"
            };
            // population growth, and the one thing driving it this month
            lines.Add("نمو السكان " + (province.GrowthPermille >= 0 ? "+" : "−") +
                      ArabicText.Digits(Math.Abs(province.GrowthPermille) / 10) + "." + ArabicText.Digits(Math.Abs(province.GrowthPermille) % 10) +
                      "% شهريًا · " + GrandStrategy.Sim.Economy.GrowthReason.LabelEn(province.GrowthReason));
            if (province.Building != 0 || province.BuildProgress > 0)
                lines.Add("بناء " + Buildings.NameOf((BuildingKind)province.Building) +
                          (province.BuildProgress > 0 ? " · " + ArabicText.Digits(province.BuildProgress) + "%" : ""));
            lines.Add("غذاء " + ArabicText.Digits(province.Food) + " · مياه " + ArabicText.Digits(province.Water) +
                      " · سلع " + ArabicText.Digits(province.Goods) + " · سلاح " + ArabicText.Digits(province.Weapons));
            if (province.IsOccupied && controller != null)
                lines.Add("محتلة من " + controller.NameArabic + (owner != null ? " بدل " + owner.NameArabic : ""));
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
                    ? " · حاكمها " + GrandStrategy.Sim.Map.ReligionSlot.NameArabic[controller.StateReligion]
                    : "";
                // the shares are the country's published mix spread over its provinces, not a provincial census
                lines.Add("الديانة (تقديري): " + ReligionLine(province, religionTotal) + rulerNote);
                panelReligion = faiths;
            }

            List<Army> here = world.ArmiesIn(provinceId);
            if (here.Count > 0)
            {
                for (int i = 0; i < here.Count; i++)
                {
                    NationState armyOwner = world.Nation(here[i].Nation);
                    lines.Add("جيش " + (armyOwner != null ? armyOwner.NameArabic : "?") + ": " +
                              ArabicText.Digits(here[i].Strength) + " ألف · روح " + ArabicText.Digits(here[i].Morale));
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
                if (!canBuildHere) hint = "الولاية مش تحت يدك";
                else if (busy) hint = "في بناء شغال هنا";
                else if (!coastOk) hint = "ولاية داخلية";
                else if (!bigEnough) hint = "السكان قليلين: محتاج " + ArabicText.Digits(spec.NeedsPopulation) + " ألف";
                else if (built) hint = "مبني بالفعل";
                else if (!affordable) hint = "الخزينة مش كفاية: محتاج " + ArabicText.Digits(spec.Cost);
                else hint = "يخلص في " + ArabicText.Digits(spec.Months) + " شهر";
                build.Add(new Dictionary<string, object>
                {
                    { "kind", (int)spec.Kind },
                    { "label", spec.NameEn ?? spec.NameArabic },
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
                { "label", "Fortification" },
                { "cost", 30 },
                { "months", 0 },
                { "effect", "تحصين +١" },
                { "category", (int)BuildingCategory.Civic },
                { "categoryName", "Civic" },
                { "built", false },
                { "progress", 0 },
                { "enabled", canBuildHere && province.Fortification < 10 && player != null && player.Treasury >= 30 },
                { "hint", province.Fortification >= 10 ? "أقصى تحصين" : (canBuildHere ? "فوري" : "الولاية مش تحت يدك") }
            });

            List<object> actions = new List<object>();
            bool mine = player != null && province.Owner == player.Id;
            bool enemy = player != null && owner != null && owner.Id != player.Id && player.IsAtWarWith(owner.Id);
            actions.Add(Action("recruit", "جنّد جيش", mine, mine ? "جيش جديد في الولاية" : "ولاية مش بتاعتك"));
            if (player != null && enemy)
            {
                bool canCede = province.Owner == player.Id && province.Controller == player.Id && !province.IsCapital;
                actions.Add(Action("peacecede", "تنازل عن الولاية للسلام", canCede,
                    canCede ? "بتسيب الولاية للعدو وبتوقف الحرب" : "مش ولاية بتاعتك أو دي العاصمة"));
            }
            if (player != null)
            {
                bool strikeOk = player.HasWarhead && enemy;
                string strikeHint;
                if (!player.HasWarhead) strikeHint = "مفيش قنبلة جاهزة";
                else if (!enemy) strikeHint = "مفيش حرب معاهم";
                else strikeHint = "بتمسح البناء وتنصّف السكان، وبتكلّفك سمعتك";
                actions.Add(Action("nukestrike", "اضرب نووي", strikeOk, strikeHint));
            }
            if (owner != null && player != null && owner.Id != player.Id)
            {
                actions.Add(Action("war", "أعلن حرب", !player.IsAtWarWith(owner.Id), owner.NameArabic));
                actions.Add(Action("peace", "اعرض سلام", player.IsAtWarWith(owner.Id), owner.NameArabic));
                actions.Add(Action("alliance", "تحالف", !player.IsAlliedWith(owner.Id), owner.NameArabic));
                actions.Add(Action("spy", "جواسيس", true, "حوالين " + ArabicText.Digits(50) + " من الخزينة"));
            }
            if (enemy && player != null && player.ArmyIds.Count > 0)
                actions.Add(Action("move", "حرّك جيش", true, "اختار جيش من الخريطة الأول"));

            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "province" },
                { "panel", new Dictionary<string, object>
                    {
                        { "province", provinceId },
                        { "title", geo != null ? (geo.NameArabic ?? geo.Name) : "ولاية" },
                        { "ownerTag", owner != null ? owner.Tag : "" },
                        { "ownerName", owner != null ? owner.NameArabic : "محايد" },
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
                "قوة " + ArabicText.Digits(army.Strength) + " ألف",
                "دبابات " + ArabicText.Digits(army.Tanks) + " · طيارات " + ArabicText.Digits(army.Planes) +
                    " · مضاعف القوة ×" + army.EquipmentMultiplier.ToString("0.0#", System.Globalization.CultureInfo.InvariantCulture),
                "روح " + ArabicText.Digits(army.Morale) + "/١٠٠" + "   ·   " + "إمداد " + ArabicText.Digits(army.Supply) + "/١٠٠",
                "مكان " + (at != null ? (at.NameArabic ?? at.Name) : "?"),
                army.IsMoving && army.MoveTarget >= 0 && _map.Provinces[army.MoveTarget] != null
                    ? "ماشي ناحية " + (_map.Provinces[army.MoveTarget].NameArabic ?? _map.Provinces[army.MoveTarget].Name) + " · " + ArabicText.Digits(army.MoveProgress) + "%"
                    : "واقف مكانه"
            };
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "army" },
                { "panel", new Dictionary<string, object>
                    {
                        { "army", army.Id },
                        { "title", "جيش " + (owner != null ? owner.NameArabic : "") },
                        { "ownerTag", owner != null ? owner.Tag : "" },
                        { "lines", lines },
                        { "mine", army.Nation == world.PlayerNation },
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
            actions.Add(Action("merge", "ادمج مع الجيش التاني", mine && other != null,
                other == null ? "مفيش جيش تاني هنا" : "هيضم قوته لجيشك"));
            actions.Add(Action("disband", "سرّح الجيش", mine, mine ? "الرجالة ترجع للسكان" : "مش جيشك"));
            if (player != null)
            {
                bool industry = Armament.HasMilitaryIndustry(world, player.Id);
                bool tankFull = army.Tanks >= Armament.MaxTanks;
                bool planeFull = army.Planes >= Armament.MaxPlanes;
                string tankHint = !mine ? "مش جيشك"
                    : (!industry ? "محتاج مصنع عسكري في ولاية بتاعتك"
                    : (tankFull ? "أقصى عدد دبابات في الجيش"
                    : (player.Treasury < Armament.TankCost ? "الخزينة مش كفاية: محتاج " + ArabicText.Digits(Armament.TankCost)
                    : Armament.Explain(true))));
                string planeHint = !mine ? "مش جيشك"
                    : (!industry ? "محتاج مصنع عسكري في ولاية بتاعتك"
                    : (planeFull ? "أقصى عدد طيارات في الجيش"
                    : (player.Treasury < Armament.PlaneCost ? "الخزينة مش كفاية: محتاج " + ArabicText.Digits(Armament.PlaneCost)
                    : Armament.Explain(false))));
                actions.Add(Action("tanks", "اشتري دبابة", mine && industry && !tankFull && player.Treasury >= Armament.TankCost, tankHint));
                actions.Add(Action("planes", "اشتري طيارة", mine && industry && !planeFull && player.Treasury >= Armament.PlaneCost, planeHint));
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
                actions.Add(Action("acceptpeace", "اعرض سلام أبيض", atWar, atWar ? "من غير فلوس ولا أرض" : "مفيش حرب"));
                actions.Add(Action("peacetribute", "اعرض سلام بجزية", atWar && player.Treasury >= 100,
                    atWar ? "١٠٠ من الخزينة هما بياخدوها" : "مفيش حرب"));
                actions.Add(Action("acceptalliance", "اقبل التحالف", !allied && !atWar,
                    atWar ? "انتوا في حرب" : (allied ? "انتوا حلفاء بالفعل" : "هيخلي حد جنبك")));
                actions.Add(Action("breaktreaty", "اقطع الاتفاق", allied, allied ? "هيسيب أثر" : "مفيش اتفاق"));
                actions.Add(Action("tribute", "ادفع جزية", !atWar && player.Treasury >= 100,
                    player.Treasury >= 100 ? "١٠٠ من الخزينة" : "الخزينة مش كفاية"));
                actions.Add(Action("rebels", "موّل المتمردين", !atWar && player.Treasury >= 50,
                    player.Treasury >= 50 ? "٥٠ من الخزينة" : "الخزينة مش كفاية"));
                int mine = CountProvinces(world, player.Id);
                int theirs = CountProvinces(world, otherByte);
                bool canSubmit = !other.IsDefeated && other.Subject == SubjectKind.Independent &&
                                 player.Overlord == Subjects.NoOverlord &&
                                 (atWar || mine >= theirs * 2) && player.Treasury >= Subjects.DemandCost;
                string submitHint;
                if (other.Subject != SubjectKind.Independent) submitHint = "تحت حماية " + world.Nation(other.Overlord).NameArabic;
                else if (player.Overlord != Subjects.NoOverlord) submitHint = "انت نفسك تابع";
                else if (!atWar && mine < theirs * 2) submitHint = "لازم تكسبها حرب أو تبقى ضعفها";
                else if (player.Treasury < Subjects.DemandCost) submitHint = "الخزينة مش كفاية";
                else submitHint = Subjects.DemandCost + " من الخزينة، وبتحارب معاك";
                actions.Add(Action("submit", "اخضعه تابع", canSubmit, submitHint));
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
                        ? world.Nation(other.Overlord).NameArabic : "" },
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
                { "title", "الدبلوماسية" },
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
                others.Add(member.NameArabic);
            }
            return new Dictionary<string, object>
            {
                { "name", bloc.NameArabic },
                { "emblem", bloc.Emblem },
                { "emblemTag", string.IsNullOrEmpty(bloc.LeadTag) ? StrongestMemberTag(world, bloc) : bloc.LeadTag },
                { "members", others.Count },
                { "names", others },
                { "note", "لو حد هجم على عضو، باقي الحلف بيدخل الحرب — ومينفعش تعلن حرب على عضو معاك" }
            };
        }

        /// <summary>The console's buttons, with the world's cheat flag in front of them.</summary>
        private static List<object> CheatRows()
        {
            List<object> rows = new List<object>();
            for (int cheat = 1; cheat <= Cheats.Count; cheat++)
                rows.Add(new Dictionary<string, object>
                {
                    { "which", cheat },
                    { "label", Cheats.NameArabicOf(cheat) },
                    { "hint", Cheats.HintOf(cheat) },
                    { "max", cheat == Cheats.Money ? Cheats.MaxMoney : (cheat == Cheats.Manpower ? Cheats.MaxManpower : 100) }
                });
            return rows;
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
                { "terms", "سلام أبيض: الحرب بتوقف وكل حد بيفضل في أرضه" },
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
                { "terms", "تبقى تابعة ليهم، وبيوقفوا الحرب" },
                { "daysLeft", player.DemandExpiresTick > 0 ? (int)Math.Max(0, (player.DemandExpiresTick - world.Tick) / 24) : -1 },
                { "cost", "لو رفضت: غضبهم بيزيد ٦٠ واستقرارك بينزل ٥" }
            };
        }

        /// <summary>The nuclear programme as the nation drawer needs it: how far along, what it needs, and the
        /// one line saying why the fund button cannot be used.</summary>
        private static Dictionary<string, object> NuclearPayload(WorldState world, NationState player)
        {
            string reason;
            bool canFund = Nuclear.PrerequisiteMet(world, player, out reason) && player.Treasury >= Nuclear.FundCost;
            if (string.IsNullOrEmpty(reason) && player.Treasury < Nuclear.FundCost) reason = "الخزينة مش كفاية: محتاج ٦٠";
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
                { "hint", canFund ? "خطوة واحدة: +٨ من غير ما حد يعرف" : reason },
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
                        ArabicText.Digits(province.Religion[order[i]] * 100 / total) + "٪";
            }
            if (order.Count > 2) text += " · غيرهم " + ArabicText.Digits(order.Count - 2) + " طوائف";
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
                            { "title", "ليه هجم عليّ؟" },
                            { "empty", true },
                            { "lines", new List<object> { "مفيش قرار عدائي اتسجل ضدك لسه. أي قرار بياخده أي بلد بيتسجل، فلما يحصل هتلاقي التفاصيل هنا." } },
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
                    { "points", Math.Round(explanation.Factors[i].Points, 1) }
                });
            }
            List<object> alternatives = new List<object>();
            for (int i = 0; i < explanation.Alternatives.Count; i++)
            {
                alternatives.Add(new Dictionary<string, object>
                {
                    { "label", explanation.Alternatives[i].Label },
                    { "score", Math.Round(explanation.Alternatives[i].Score, 1) }
                });
            }
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "why" },
                { "why", new Dictionary<string, object>
                    {
                        { "title", "ليه هجم عليّ؟" },
                        { "empty", false },
                        { "summary", explanation.Summary },
                        { "actor", explanation.NationName },
                        { "target", explanation.TargetName },
                        { "action", explanation.ActionLabel },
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
                        { "lines", new List<object> { explanation.Summary } }
                    }
                }
            };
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
                        { "title", "تقرير الغياب" },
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
                rows.Add(Row("ولايات", ArabicText.Digits(world.CountProvincesOf(player.Id))));
                rows.Add(Row("خزينة", ArabicText.Digits(player.Treasury)));
                rows.Add(Row("جنود", ArabicText.Digits(player.Manpower)));
                rows.Add(Row("سمعة", ArabicText.Digits((int)Math.Round(player.ReputationScore() * 100)) + "%"));
                rows.Add(Row("حروب أعلنتها", ArabicText.Digits(player.WarsDeclared)));
                rows.Add(Row("ولايات خدتها", ArabicText.Digits(player.ProvincesTaken)));
                rows.Add(Row("عهود خرقتها", ArabicText.Digits(player.TreatyBreaks)));
            }
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "score" },
                { "rows", rows },
                { "title", "حساب الحملة" }
            };
        }

        private Dictionary<string, object> Memory(int provinceId)
        {
            if (_sim == null) return Error("no game running");
            return new Dictionary<string, object>
            {
                { "ok", true }, { "kind", "memory" },
                { "title", "ذاكرة الولاية" },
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
                { "message", "الحملة اتحفظت" }
            };
        }

        /// <summary>A save written before provinces carried their names still has to read as places, not numbers.</summary>
        private void FillProvinceNames(WorldState world)
        {
            for (int i = 0; i < world.Provinces.Length && i < _map.ProvinceCount; i++)
            {
                ProvinceState province = world.Provinces[i];
                if (!string.IsNullOrEmpty(province.NameArabic)) continue;
                ProvinceDefinition definition = _map.Provinces[i];
                province.NameArabic = string.IsNullOrEmpty(definition.NameArabic) ? definition.Name : definition.NameArabic;
            }
        }

        private Dictionary<string, object> LoadGame()
        {
            if (_sim == null || _lastSave == null) return Error("مفيش حملة محفوظة");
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
            List<string> parts = new List<string>();
            if (spec.Movement > 0) parts.Add("سرعة الجيش +" + Percent(spec.Movement));
            if (spec.Defense > 0) parts.Add("تحصين +" + ArabicText.Digits(spec.Defense));
            if (spec.Food > 0) parts.Add("غذاء +" + Percent(spec.Food));
            if (spec.Water > 0) parts.Add("مياه +" + Percent(spec.Water));
            if (spec.Goods > 0) parts.Add("سلع +" + Percent(spec.Goods));
            if (spec.Weapons > 0) parts.Add("سلاح +" + Percent(spec.Weapons));
            if (spec.Trade > 0) parts.Add("تجارة +" + Percent(spec.Trade));
            if (spec.Tax > 0) parts.Add("ضرائب +" + Percent(spec.Tax));
            return parts.Count == 0 ? "—" : string.Join(" · ", parts.ToArray());
        }

        private static string Percent(double value)
        {
            return ArabicText.Digits((int)Math.Round(value * 100)) + "٪";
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
                    mine.Add(LoanRow(world, loan, loan.Lender == 0 ? "صندوق النقد" : world.Nation(loan.Lender).NameArabic));
                }
                else if (loan.Lender == player.Id)
                {
                    lent += loan.Outstanding;
                    theirs.Add(LoanRow(world, loan, world.Nation(loan.Borrower).NameArabic));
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
                    { "name", other.NameArabic },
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
                        { "name", member.NameArabic },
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
                    { "name", member.NameArabic },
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
                    { "name", other.NameArabic },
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
