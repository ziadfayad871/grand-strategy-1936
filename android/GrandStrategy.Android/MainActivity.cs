using System;
using System.IO;
using System.Text;
using Android.App;
using Android.OS;
using Android.Runtime;
using Android.Views;
using Android.Widget;
using Android.Graphics;
using Android.Util;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Ai;
using GrandStrategy.Sim.World;
using GrandStrategy.Sim.CatchUp;
using GrandStrategy.Sim.Events;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Android
{
    [Activity(Label = "Grand Strategy", MainLauncher = true, Theme = "@android:style/Theme.NoTitleBar.Fullscreen")]
    public class MainActivity : Activity
    {
        private const string Tag = "GS";

        /// <summary>The eras this build ships, newest first: today's borders by default, 1936 kept behind the switch.</summary>
        private static readonly string[] MapAssets = { "world-2026.gsmap", "world-1936.gsmap" };
        private static readonly string[] EraLabels = { "\u0662\u0660\u0662\u0666", "\u0661\u0669\u0663\u0666" };

        private ProvinceMap[] _maps;
        private ProvinceMap _map;
        private Simulation _simulation;
        private MapView _mapView;
        private FrameLayout _root;
        private TextView _dateText, _statsText, _provinceTitle, _provinceSub, _clockButton, _whyButton, _warButton;
        private ImageView _playerFlag;
        private TextView _recruitButton, _peaceButton, _allianceButton, _spyButton, _menuButton, _speedButton, _eventLine, _chip;
        private bool _running;
        private int _speed = 2;
        private int _lastSeenEvent;
        private bool _defeatShown;
        private ServerClient _client;
        private long _lastServerTick;
        private bool _shared;
        private int _selectedArmyId = -1;
        private Handler _handler;
        private Java.Lang.Runnable _ticker;

        protected override void OnCreate(Bundle savedInstanceState)
        {
            base.OnCreate(savedInstanceState);
            AppDomain.CurrentDomain.UnhandledException += delegate (object sender, UnhandledExceptionEventArgs args)
            {
                ShowError("AppDomain", args.ExceptionObject as Exception);
            };
            AndroidEnvironment.UnhandledExceptionRaiser += delegate (object sender, RaiseThrowableEventArgs args)
            {
                ShowError("AndroidEnvironment", args.Exception);
                args.Handled = true;
            };

            try
            {
                _maps = new ProvinceMap[MapAssets.Length];
                for (int i = 0; i < MapAssets.Length; i++)
                {
                    byte[] bytes;
                    using (Stream stream = Assets.Open(MapAssets[i]))
                    using (MemoryStream memory = new MemoryStream())
                    {
                        stream.CopyTo(memory);
                        bytes = memory.ToArray();
                    }
                    _maps[i] = ProvinceMap.FromBytes(bytes);
                }
                _map = _maps[0];
                _handler = new Handler(Looper.MainLooper);
                _ticker = new Java.Lang.Runnable(Tick);
                ShowStartScreen();
            }
            catch (Exception ex)
            {
                ShowError("OnCreate", ex);
            }
        }

        private void ShowStartScreen()
        {
            _root = new FrameLayout(this);
            StartView start = new StartView(this, EraLabels, _maps);
            start.NationChosen += delegate (ProvinceMap map, byte nation)
            {
                _map = map;
                StartGame(nation);
            };
            start.SharedRequested += delegate { AskForServer(); };
            _root.AddView(start, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.MatchParent));
            SetContentView(_root);
        }

        private void AskForServer()
        {
            EditText input = new EditText(this);
            input.Hint = "http://عنوان-السيرفر:5099";
            input.Text = "http://10.0.2.2:5099";
            input.SetTextColor(UiTheme.Ink);
            new AlertDialog.Builder(this)
                .SetTitle("عنوان السيرفر")
                .SetView(input)
                .SetPositiveButton("اتصل", delegate
                {
                    string url = input.Text != null ? input.Text.Trim() : "";
                    if (url.Length == 0) return;
                    ServerClient client = new ServerClient(url);
                    client.Player = "ziad";
                    System.Threading.Tasks.Task.Run(async delegate
                    {
                        bool ok = await client.Health();
                        RunOnUiThread(delegate
                        {
                            if (!ok) { ShowError("Server", new Exception("مش قادر أوصل للسيرفر: " + url)); return; }
                            _client = client;
                            _shared = true;
                            ShowStartScreen();
                        });
                    });
                })
                .SetNegativeButton("إلغاء", delegate { })
                .Show();
        }

        private void StartGame(byte nation)
        {
            System.Threading.Tasks.Task.Run(async delegate
            {
                try
                {
                    if (_shared && _client != null)
                    {
                        string refusal = await _client.Claim(nation);
                        if (refusal != null)
                        {
                            RunOnUiThread(delegate { ShowError("Claim", new Exception("الدولة محجوزة: " + refusal)); });
                            return;
                        }
                    }
                    Simulation simulation = Simulation.CreateNew(_map, 1936UL, new SimulationConfig(), nation);
                    RunOnUiThread(delegate
                    {
                        BuildGameView(simulation);
                        if (_shared) StartSharedPolling();
                    });
                }
                catch (Exception ex)
                {
                    RunOnUiThread(delegate { ShowError("StartGame", ex); });
                }
            });
        }

        private void StartSharedPolling()
        {
            if (_client == null) return;
            _handler.PostDelayed(new Java.Lang.Runnable(PollServer), 800);
        }

        private void PollServer()
        {
            if (!_shared || _client == null || _simulation == null) return;
            ServerClient client = _client;
            long since = _lastServerTick;
            System.Threading.Tasks.Task.Run(async delegate
            {
                try
                {
                    SharedState state = await client.State(since);
                    RunOnUiThread(delegate { ApplySharedState(state); });
                }
                catch (Exception ex)
                {
                    RunOnUiThread(delegate { _eventLine.Text = "السيرفر مش متاح: " + ex.Message; });
                }
            });
            _handler.PostDelayed(new Java.Lang.Runnable(PollServer), 2500);
        }

        private void ApplySharedState(SharedState state)
        {
            if (state == null || _simulation == null) return;
            WorldState world = _simulation.World;
            bool ownersChanged = false;
            if (state.Provinces != null)
            {
                for (int i = 0; i < state.Provinces.Count; i++)
                {
                    SharedProvince p = state.Provinces[i];
                    if (p.Id < 0 || p.Id >= world.Provinces.Length) continue;
                    if (world.Provinces[p.Id].Owner != p.Owner || world.Provinces[p.Id].Controller != p.Controller)
                    {
                        world.Provinces[p.Id].Owner = p.Owner;
                        world.Provinces[p.Id].Controller = p.Controller;
                        ownersChanged = true;
                    }
                }
            }
            if (state.Armies != null)
            {
                world.Armies.Clear();
                for (int i = 0; i < state.Armies.Count; i++)
                {
                    SharedArmy a = state.Armies[i];
                    world.Armies.Add(new Army
                    {
                        Id = a.Id,
                        Nation = a.Nation,
                        ProvinceId = a.Province,
                        Strength = a.Strength,
                        Morale = a.Morale,
                        Supply = 100,
                        Stance = ArmyStance.Defensive,
                        MoveTarget = -1,
                        GeneralId = -1
                    });
                }
            }
            if (state.Nations != null)
            {
                for (int i = 0; i < state.Nations.Count; i++)
                {
                    SharedNation n = state.Nations[i];
                    NationState local = world.Nation(n.Id);
                    if (local == null) continue;
                    local.Treasury = n.Treasury;
                    local.Manpower = n.Manpower;
                }
            }
            world.Tick = state.Tick;
            _lastServerTick = state.Tick;
            if (ownersChanged && _mapView != null) _mapView.RefreshOwners();
            Refresh();
            if (_mapView != null) _mapView.Invalidate();
        }

        private bool ApplyOrder(SimCommand command)
        {
            if (_shared && _client != null)
            {
                ServerClient client = _client;
                System.Threading.Tasks.Task.Run(async delegate { await client.Order(command); });
                return true;
            }
            return _simulation.Apply(command).Accepted;
        }

        private void BuildGameView(Simulation simulation)
        {
            try
            {
                _simulation = simulation;
                _root.RemoveAllViews();
                _mapView = new MapView(this, simulation, _map);
                _mapView.ProvinceTapped += OnProvinceTapped;
                _mapView.ArmyTapped += OnArmyTapped;
                _root.AddView(_mapView, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.MatchParent));

                // top HUD
                LinearLayout hud = new LinearLayout(this) { Orientation = Orientation.Horizontal };
                hud.Background = UiTheme.Panel(UiTheme.Paper, UiTheme.Ink, 12f, 2f);
                hud.SetPadding(22, 14, 22, 14);
                _playerFlag = new ImageView(this);
                _playerFlag.SetScaleType(ImageView.ScaleType.FitXy);
                float hudDensity = Resources.DisplayMetrics.Density;
                hud.AddView(_playerFlag, new LinearLayout.LayoutParams((int)(46 * hudDensity), (int)(31 * hudDensity)));
                _chip = UiTheme.Label(this, "", 13f, UiTheme.Paper);
                _chip.Gravity = GravityFlags.Center;
                _chip.SetPadding(14, 4, 14, 4);
                hud.AddView(_chip);
                _dateText = UiTheme.Label(this, "", 17f, UiTheme.Ink);
                hud.AddView(_dateText, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                _statsText = UiTheme.Label(this, "", 15f, UiTheme.Ink);
                _statsText.Gravity = GravityFlags.Right;
                hud.AddView(_statsText);
                _menuButton = UiTheme.Button(this, "☰", UiTheme.Ink);
                _menuButton.SetPadding(22, 6, 22, 6);
                _menuButton.Click += delegate { ShowMenu(); };
                hud.AddView(_menuButton);
                FrameLayout.LayoutParams hudParams = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.WrapContent);
                hudParams.SetMargins(24, 30, 24, 0);
                _root.AddView(hud, hudParams);

                // bottom panel
                LinearLayout panel = new LinearLayout(this) { Orientation = Orientation.Vertical };
                panel.Background = UiTheme.Panel(UiTheme.Paper, UiTheme.Ink, 12f, 2f);
                panel.SetPadding(24, 18, 24, 18);
                _provinceTitle = UiTheme.Label(this, "اختار ولاية من الخريطة", 20f, UiTheme.Ink);
                panel.AddView(_provinceTitle);
                _provinceSub = UiTheme.Label(this, "", 15f, UiTheme.Ink);
                panel.AddView(_provinceSub);
                _eventLine = UiTheme.Label(this, "", 13f, UiTheme.Warning);
                panel.AddView(_eventLine);

                LinearLayout row = new LinearLayout(this) { Orientation = Orientation.Horizontal };
                row.SetPadding(0, 14, 0, 0);
                _clockButton = UiTheme.Button(this, "تشغيل", UiTheme.Ink);
                _clockButton.Click += delegate { ToggleClock(); };
                row.AddView(_clockButton, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                _speedButton = UiTheme.Button(this, "سرعة ٢", UiTheme.Ink);
                _speedButton.Click += delegate { CycleSpeed(); };
                row.AddView(_speedButton, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                _whyButton = UiTheme.Button(this, "ليه هجم عليّ؟", UiTheme.Ink);
                _whyButton.Click += delegate { ShowWhy(); };
                row.AddView(_whyButton, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                _warButton = UiTheme.Button(this, "أعلن حرب", UiTheme.Warning);
                _warButton.Click += delegate { DeclareWarOnSelection(); };
                row.AddView(_warButton, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                panel.AddView(row);

                LinearLayout row2 = new LinearLayout(this) { Orientation = Orientation.Horizontal };
                row2.SetPadding(0, 10, 0, 0);
                _recruitButton = UiTheme.Button(this, "جنّد جيش", UiTheme.Ink);
                _recruitButton.Click += delegate { RecruitArmy(); };
                row2.AddView(_recruitButton, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                _peaceButton = UiTheme.Button(this, "اعرض سلام", UiTheme.Ink);
                _peaceButton.Click += delegate { OfferPeace(); };
                row2.AddView(_peaceButton, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                _allianceButton = UiTheme.Button(this, "تحالف", UiTheme.Ink);
                _allianceButton.Click += delegate { ProposeAlliance(); };
                row2.AddView(_allianceButton, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                _spyButton = UiTheme.Button(this, "جواسيس", UiTheme.Ink);
                _spyButton.Click += delegate { RunSpy(); };
                row2.AddView(_spyButton, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f));
                panel.AddView(row2);

                FrameLayout.LayoutParams panelParams = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.WrapContent);
                panelParams.Gravity = GravityFlags.Bottom;
                panelParams.SetMargins(24, 0, 24, 34);
                _root.AddView(panel, panelParams);

                UiTheme.Enable(_whyButton, false);
                UiTheme.Enable(_warButton, false);
                UiTheme.Enable(_recruitButton, false);
                UiTheme.Enable(_peaceButton, false);
                UiTheme.Enable(_allianceButton, false);
                UiTheme.Enable(_spyButton, false);
                Refresh();
            }
            catch (Exception ex)
            {
                ShowError("BuildGameView", ex);
            }
        }

        private void Refresh()
        {
            if (_simulation == null) return;
            WorldState world = _simulation.World;
            NationState nation = world.Nation(world.PlayerNation);
            _dateText.Text = ArabicText.DateAt(world.Tick);
            if (nation != null)
            {
                if (_playerFlag != null)
                {
                    Bitmap flag = UiTheme.Flag(this, nation.Tag);
                    if (flag != null) _playerFlag.SetImageBitmap(flag);
                }
                _statsText.Text = (nation.NameArabic ?? "") + "  ·  " +
                                  "خزينة " + ArabicText.Digits(nation.Treasury) + "  ·  " +
                                  "جنود " + ArabicText.Digits(nation.Manpower) + "  ·  " +
                                  "ولايات " + ArabicText.Digits(world.CountControlledBy(nation.Id));
            }
        }

        private void ToggleClock()
        {
            if (_simulation == null) return;
            _running = !_running;
            _clockButton.Text = _running ? "إيقاف" : "تشغيل";
            _handler.RemoveCallbacks(_ticker);
            if (!_running) return;
            if (_shared && _client != null) _handler.PostDelayed(new Java.Lang.Runnable(TickShared), DelayForSpeed());
            else _handler.PostDelayed(_ticker, DelayForSpeed());
        }

        private void TickShared()
        {
            if (!_running || _client == null) { return; }
            ServerClient client = _client;
            System.Threading.Tasks.Task.Run(async delegate { await client.Advance(1); });
            _handler.PostDelayed(new Java.Lang.Runnable(TickShared), DelayForSpeed());
        }

        private void Tick()
        {
            if (!_running || _simulation == null) return;
            try
            {
                _simulation.AdvanceOneTick();
                Refresh();
                ShowImportantEvents();
                if (_mapView != null) _mapView.Invalidate();

                if (_simulation.World.Paused)
                {
                    _running = false;
                    _clockButton.Text = "تشغيل";
                    _handler.RemoveCallbacks(_ticker);
                    return;
                }
                NationState playerState = _simulation.World.Nation(_simulation.World.PlayerNation);
                if (playerState != null && playerState.IsDefeated)
                {
                    _running = false;
                    _clockButton.Text = "تشغيل";
                    _handler.RemoveCallbacks(_ticker);
                    ShowDefeat();
                    return;
                }
            }
            catch (Exception ex)
            {
                ShowError("Tick", ex);
                return;
            }
            _handler.PostDelayed(_ticker, DelayForSpeed());
        }

        private int DelayForSpeed()
        {
            switch (_speed)
            {
                case 1: return 900;
                case 2: return 450;
                case 3: return 260;
                case 4: return 150;
                default: return 80;
            }
        }

        private void CycleSpeed()
        {
            _speed = _speed >= 5 ? 1 : _speed + 1;
            _speedButton.Text = "سرعة " + ArabicText.Digits(_speed);
        }

        private void ShowImportantEvents()
        {
            var events = _simulation.World.Events;
            byte player = _simulation.World.PlayerNation;
            string latest = null;
            for (int i = _lastSeenEvent; i < events.Count; i++)
            {
                SimEvent evt = events[i];
                if (!evt.Visibility.IsVisibleTo(player)) continue;
                switch (evt.Type)
                {
                    case EventType.WarDeclared:
                        latest = "حرب: " + NationName(evt.Actor) + " على " + NationName(evt.Target);
                        break;
                    case EventType.ProvinceOccupied:
                        latest = "ولاية اتاخدت: " + NationName(evt.Actor) + " ← " + NationName(evt.Target);
                        break;
                    case EventType.PeaceSigned:
                        latest = "سلام بين " + NationName(evt.Actor) + " و" + NationName(evt.Target);
                        break;
                    case EventType.NationDefeated:
                        latest = "دولة انتهت: " + NationName(evt.Target);
                        break;
                    case EventType.SituationRaised:
                        latest = "موقف جديد محتاج قرار";
                        break;
                    case EventType.BattleFought:
                        latest = "معركة في ولاية " + ArabicText.Digits(evt.ProvinceId);
                        break;
                }
            }
            _lastSeenEvent = events.Count;
            if (latest != null) _eventLine.Text = latest;
        }

        private string NationName(byte id)
        {
            NationState nation = _simulation.World.Nation(id);
            return nation != null ? nation.NameArabic : "";
        }

        private void ShowDefeat()
        {
            if (_defeatShown || _simulation == null) return;
            _defeatShown = true;
            DefeatFinding finding = DefeatAnalysis.Analyse(_simulation.World, _simulation.World.PlayerNation);
            string text = finding != null && finding.Found
                ? finding.Cause + "\n" + finding.Explanation + "\n" + finding.DateText
                : "دولتك انتهت.";
            new AlertDialog.Builder(this).SetTitle("انتهت الحملة").SetMessage(text).SetPositiveButton("تمام", delegate { }).Show();
        }

        private void OnProvinceTapped(int provinceId)
        {
            if (provinceId < 0 || _simulation == null) return;

            if (_selectedArmyId >= 0)
            {
                Army marching = _simulation.World.ArmyById(_selectedArmyId);
                if (marching != null && marching.Nation == _simulation.World.PlayerNation && marching.ProvinceId != provinceId)
                {
                    bool moved = ApplyOrder(new SimCommand(CommandType.MoveArmy, _simulation.World.PlayerNation,
                        _simulation.World.Tick, 0, provinceId, _selectedArmyId));
                    _provinceSub.Text = moved ? "أمر التحرك اتقبل" : "التحرك مرفوض";
                    _mapView.Invalidate();
                    return;
                }
            }

            _simulation.Apply(SimCommand.Select(_simulation.World.PlayerNation, provinceId, _simulation.World.Tick));
            ProvinceDefinition province = _map.Provinces[provinceId];
            NationDefinition owner = _map.Nation(province.NationId);
            _provinceTitle.Text = province.NameArabic ?? province.Name ?? "";
            int history = ProvinceMemoryService.History(_simulation.World, provinceId).Count;
            double reputation = owner != null ? ProvinceMemoryService.Reputation(_simulation.World, owner.Id) : 0;
            _provinceSub.Text = (owner != null ? (owner.NameArabic ?? owner.Name ?? "") : "بدون دولة") +
                                "  ·  ولاية " + ArabicText.Digits(province.Id) +
                                "  ·  سمعة " + ArabicText.Digits((int)Math.Round(reputation * 100)) + "%" +
                                "  ·  أحداث " + ArabicText.Digits(history);
            UpdateActions(province);
            _mapView.Invalidate();
        }

        private void OnArmyTapped(int armyId)
        {
            if (_simulation == null || _mapView == null) return;
            Army army = _simulation.World.ArmyById(armyId);
            if (army == null) return;
            _mapView.SelectedArmyId = armyId;
            _selectedArmyId = armyId;
            NationState nation = _simulation.World.Nation(army.Nation);
            _provinceTitle.Text = "جيش " + (nation != null ? nation.NameArabic : "");
            _provinceSub.Text = ArabicText.Digits(army.Strength) + " ألف · معنويات " + ArabicText.Digits(army.Morale);
            _mapView.Invalidate();
        }

        private void UpdateActions(ProvinceDefinition province)
        {
            byte owner = province.NationId;
            byte player = _simulation.World.PlayerNation;
            NationState self = _simulation.World.Nation(player);
            bool foreign = owner != 0 && owner != player;
            bool atWar = foreign && self != null && self.AtWarWith.Contains(owner);
            bool mine = owner == player;
            bool allied = foreign && self != null && self.Allies.Contains(owner);
            UiTheme.Enable(_whyButton, foreign);
            UiTheme.Enable(_warButton, foreign && !atWar);
            UiTheme.Enable(_recruitButton, mine);
            UiTheme.Enable(_peaceButton, atWar);
            UiTheme.Enable(_allianceButton, foreign && !atWar && !allied);
            UiTheme.Enable(_spyButton, foreign && !mine);
        }

        private void DeclareWarOnSelection()
        {
            if (_simulation == null) return;
            int provinceId = _simulation.World.SelectedProvince;
            if (provinceId < 0) return;
            byte owner = _map.Provinces[provinceId].NationId;
            bool ok = ApplyOrder(new SimCommand(CommandType.DeclareWar, _simulation.World.PlayerNation, _simulation.World.Tick, owner));
            NationState nation = _simulation.World.Nation(owner);
            _provinceSub.Text = ok
                ? "إعلان الحرب على " + (nation != null ? nation.NameArabic : "")
                : "إعلان الحرب مرفوض";
            UpdateActions(_map.Provinces[provinceId]);
            _mapView.Invalidate();
        }

        private void RecruitArmy()
        {
            if (_simulation == null) return;
            int provinceId = _simulation.World.SelectedProvince;
            if (provinceId < 0)
            {
                NationDefinition own = _map.Nation(_simulation.World.PlayerNation);
                if (own == null) { _provinceSub.Text = "مافيش عاصمة معروفة"; return; }
                provinceId = own.CapitalProvince;
            }
            bool ok = ApplyOrder(new SimCommand(CommandType.RecruitArmy, _simulation.World.PlayerNation,
                _simulation.World.Tick, 0, provinceId));
            _provinceSub.Text = ok ? "اتجنّد جيش جديد" : "التجنيد مرفوض - محتاج خزينة وجنود";
            Refresh();
            _mapView.Invalidate();
        }

        private void OfferPeace()
        {
            if (_simulation == null) return;
            int provinceId = _simulation.World.SelectedProvince;
            if (provinceId < 0) return;
            byte owner = _map.Provinces[provinceId].NationId;
            bool ok = ApplyOrder(new SimCommand(CommandType.OfferPeace, _simulation.World.PlayerNation,
                _simulation.World.Tick, owner));
            NationState nation = _simulation.World.Nation(owner);
            _provinceSub.Text = ok
                ? "اتوقّع السلام مع " + (nation != null ? nation.NameArabic : "")
                : "السلام مرفوض - الطرف التاني مش مستعد";
            UpdateActions(_map.Provinces[provinceId]);
            Refresh();
        }

        private void ProposeAlliance()
        {
            if (_simulation == null) return;
            int provinceId = _simulation.World.SelectedProvince;
            if (provinceId < 0) return;
            byte owner = _map.Provinces[provinceId].NationId;
            bool ok = ApplyOrder(new SimCommand(CommandType.ProposeAlliance, _simulation.World.PlayerNation,
                _simulation.World.Tick, owner));
            NationState nation = _simulation.World.Nation(owner);
            _provinceSub.Text = ok
                ? "اتعمل تحالف مع " + (nation != null ? nation.NameArabic : "")
                : "التحالف مرفوض";
            UpdateActions(_map.Provinces[provinceId]);
        }

        private void RunSpy()
        {
            if (_simulation == null) return;
            int provinceId = _simulation.World.SelectedProvince;
            if (provinceId < 0) return;
            bool ok = ApplyOrder(new SimCommand(CommandType.RunSpyMission, _simulation.World.PlayerNation,
                _simulation.World.Tick, 0, provinceId, -1, 0, 0));
            _provinceSub.Text = ok ? "اتبعت جاسوس - التكلفة ١٥" : "الجاسوس مرفوض - الخزينة مش كفاية";
            Refresh();
        }

        private void ShowProvinceHistory()
        {
            if (_simulation == null) return;
            int provinceId = _simulation.World.SelectedProvince;
            if (provinceId < 0) { _provinceSub.Text = "اختار ولاية الأول"; return; }
            var lines = ProvinceMemoryService.History(_simulation.World, provinceId);
            StringBuilder builder = new StringBuilder();
            if (lines.Count == 0) builder.AppendLine("مفيش أحداث مسجّلة على الولاية دي.");
            for (int i = 0; i < lines.Count && i < 20; i++) builder.AppendLine("• " + lines[i].DateText + " — " + lines[i].Text);
            ProvinceDefinition province = _map.Provinces[provinceId];
            new AlertDialog.Builder(this)
                .SetTitle((province.NameArabic ?? province.Name ?? "") + " · ذاكرة الولاية")
                .SetMessage(builder.ToString())
                .SetPositiveButton("تمام", delegate { })
                .Show();
        }

        private void ShowMenu()
        {
            if (_simulation == null) return;
            string[] items = new string[]
            {
                "قدّم ٣٠ يوم واحكيلي إيه اللي حصل",
                "كتاب الحملة",
                "احفظ اللعبة",
                "حمّل آخر حفظ",
                "ذاكرة الولاية",
                "نتيجتي في التحدي"
            };
            AlertDialog dialog = new AlertDialog.Builder(this).SetTitle("القائمة").SetItems(items, delegate (object sender, global::Android.Content.DialogClickEventArgs e)
            {
                try
                {
                    if (e.Which == 0) FastForward();
                    else if (e.Which == 1) ShowCampaignBook();
                    else if (e.Which == 2) SaveGame();
                    else if (e.Which == 3) LoadGame();
                    else if (e.Which == 4) ShowProvinceHistory();
                    else if (e.Which == 5) ShowScore();
                }
                catch (Exception ex)
                {
                    ShowError("Menu", ex);
                }
            }).Create();
            dialog.Show();
        }

        private void FastForward()
        {
            WorldState world = _simulation.World;
            long target = world.Tick + 720;
            CatchUpReport report = CatchUpRunner.Run(_simulation, target, 240);
            StringBuilder builder = new StringBuilder();
            builder.AppendLine("من " + ArabicText.DateAt(report.FromTick) + " إلى " + ArabicText.DateAt(report.ToTick));
            builder.AppendLine("حروب اتعملت: " + ArabicText.Digits(report.WarsDeclared));
            builder.AppendLine("ولايات اتاخدت: " + ArabicText.Digits(report.ProvincesTaken));
            builder.AppendLine("معارك: " + ArabicText.Digits(report.BattlesFought));
            builder.AppendLine("دول انتهت: " + ArabicText.Digits(report.NationsDefeated));
            if (report.Items.Count > 0)
            {
                builder.AppendLine("");
                int shown = 0;
                for (int i = 0; i < report.Items.Count && shown < 12; i++)
                {
                    CatchUpItem item = report.Items[i];
                    builder.AppendLine("• " + item.When + " — " + item.ActorName + (item.TargetName != null ? " ← " + item.TargetName : ""));
                    shown++;
                }
            }
            new AlertDialog.Builder(this).SetTitle("اللي حصل وانت بعيد").SetMessage(builder.ToString()).SetPositiveButton("تمام", delegate { }).Show();
            Refresh();
            _mapView.Invalidate();
        }

        private void ShowCampaignBook()
        {
            string book = CampaignBook.Build(_simulation.World, _simulation.World.PlayerNation);
            ScrollView scroll = new ScrollView(this);
            scroll.SetBackgroundColor(UiTheme.Paper);
            TextView view = UiTheme.Label(this, book, 15f, UiTheme.Ink);
            view.SetPadding(28, 28, 28, 28);
            scroll.AddView(view);
            new AlertDialog.Builder(this).SetTitle("كتاب الحملة").SetView(scroll).SetPositiveButton("تمام", delegate { }).Show();
        }

        private void SaveGame()
        {
            byte[] bytes = _simulation.Save();
            File.WriteAllBytes(System.IO.Path.Combine(FilesDir.AbsolutePath, "campaign.gsav"), bytes);
            _provinceSub.Text = "اتحفظت اللعبة · " + ArabicText.Digits(bytes.Length) + " بايت";
        }

        private void LoadGame()
        {
            string path = System.IO.Path.Combine(FilesDir.AbsolutePath, "campaign.gsav");
            if (!File.Exists(path)) { _provinceSub.Text = "مافيش حفظ قديم"; return; }
            byte[] bytes = File.ReadAllBytes(path);
            Simulation loaded = Simulation.Load(bytes, _map, new SimulationConfig());
            BuildGameView(loaded);
            _provinceSub.Text = "اتحمّلت اللعبة";
        }

        private void ShowScore()
        {
            GrandStrategy.Sim.Challenges.ChallengeResult score =
                GrandStrategy.Sim.Challenges.ChallengeMode.Score(_simulation.World, "زياد");
            new AlertDialog.Builder(this).SetTitle("نتيجتك").SetMessage(score.ToLine()).SetPositiveButton("تمام", delegate { }).Show();
        }

        private void ShowWhy()
        {
            if (_simulation == null) return;
            int provinceId = _simulation.World.SelectedProvince;
            if (provinceId < 0) return;
            byte owner = _map.Provinces[provinceId].NationId;
            byte player = _simulation.World.PlayerNation;

            DecisionRecord record = null;
            var decisions = _simulation.World.Decisions.All;
            for (int i = decisions.Count - 1; i >= 0; i--)
            {
                if (decisions[i].Nation == owner && decisions[i].TargetNation == player) { record = decisions[i]; break; }
            }
            string text = record == null
                ? "لا يوجد قرار مسجّل من هذه الدولة ضدك بعد."
                : FormatExplanation(ExplanationPanel.Explain(_simulation.World, record.Nation, record.TargetNation, record.Action));

            AlertDialog dialog = new AlertDialog.Builder(this).SetTitle("ليه هجم عليّ؟").SetMessage(text).SetPositiveButton("تمام", delegate { }).Create();
            dialog.Show();
        }

        private static string FormatExplanation(Explanation explanation)
        {
            if (explanation == null) return "لا يوجد قرار مسجّل.";
            StringBuilder builder = new StringBuilder();
            builder.AppendLine(explanation.Summary);
            builder.AppendLine(explanation.NationName + " ← " + explanation.TargetName + " · " + explanation.ActionLabel + " · " + explanation.DateText);
            builder.AppendLine("النتيجة: " + explanation.ScoreText);
            for (int i = 0; i < explanation.Factors.Count; i++) builder.AppendLine("• " + explanation.Factors[i].Label + ": " + explanation.Factors[i].PointsText);
            if (explanation.Alternatives != null && explanation.Alternatives.Count > 0)
            {
                builder.AppendLine("البدائل:");
                for (int i = 0; i < explanation.Alternatives.Count; i++)
                    builder.AppendLine((explanation.Alternatives[i].Chosen ? "✔ " : "  ") + explanation.Alternatives[i].Label + ": " + explanation.Alternatives[i].ScoreText);
            }
            for (int i = 0; i < explanation.Counterfactuals.Count; i++) builder.AppendLine("• " + explanation.Counterfactuals[i]);
            return builder.ToString();
        }

        private void ShowError(string stage, Exception exception)
        {
            string text = stage + "\n" + Describe(exception);
            Log.Error(Tag, text);
            try { File.WriteAllText(System.IO.Path.Combine(FilesDir.AbsolutePath, "last-error.txt"), text); } catch { }
            RunOnUiThread(delegate
            {
                try
                {
                    ScrollView scroll = new ScrollView(this);
                    scroll.SetBackgroundColor(UiTheme.Paper);
                    TextView view = new TextView(this);
                    view.Text = text;
                    view.TextSize = 13f;
                    view.SetTextColor(UiTheme.Warning);
                    view.SetPadding(24, 24, 24, 24);
                    scroll.AddView(view);
                    SetContentView(scroll);
                }
                catch { }
            });
        }

        private static string Describe(Exception exception)
        {
            if (exception == null) return "unknown error";
            StringBuilder builder = new StringBuilder();
            Exception current = exception;
            int depth = 0;
            while (current != null && depth < 4)
            {
                builder.Append(current.GetType().FullName).Append(": ").Append(current.Message).Append('\n');
                builder.Append(current.StackTrace).Append('\n');
                current = current.InnerException;
                depth++;
            }
            return builder.ToString();
        }
    }
}
