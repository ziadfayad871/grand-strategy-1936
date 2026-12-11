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

namespace GrandStrategy.Android
{
    /// <summary>
    /// v0.1.1: every failure on the way to the first frame is caught and shown on screen as text, because the
    /// previous build closed silently on the phone. The map is loaded and the world built off the UI thread,
    /// with a visible loading state, so a slow first frame cannot look like a crash.
    /// </summary>
    [Activity(Label = "1936", MainLauncher = true, Theme = "@android:style/Theme.NoTitleBar")]
    public class MainActivity : Activity
    {
        private const string Tag = "GS1936";
        private const string MapAsset = "world-1936.gsmap";

        private LinearLayout _root;
        private TextView _status;
        private Button _clockButton;
        private MapView _mapView;
        private Simulation _simulation;
        private bool _running;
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
                BuildShell("جارٍ تحميل الخريطة…");
            }
            catch (Exception ex)
            {
                ShowError("OnCreate", ex);
                return;
            }

            System.Threading.Tasks.Task.Run(delegate
            {
                try
                {
                    LoadWorld();
                }
                catch (Exception ex)
                {
                    RunOnUiThread(delegate { ShowError("LoadWorld", ex); });
                }
            });
        }

        private void BuildShell(string message)
        {
            _root = new LinearLayout(this) { Orientation = Orientation.Vertical };

            TextView loading = new TextView(this);
            loading.Text = message;
            loading.TextSize = 20f;
            loading.SetTextColor(Color.ParseColor("#38342A"));
            loading.Gravity = GravityFlags.Center;
            loading.SetBackgroundColor(Color.ParseColor("#F6EEDC"));
            _root.AddView(loading, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, 0, 1f));

            LinearLayout bar = new LinearLayout(this) { Orientation = Orientation.Horizontal };
            bar.SetBackgroundColor(Color.ParseColor("#F6EEDC"));
            bar.SetPadding(16, 10, 16, 10);

            _clockButton = new Button(this);
            _clockButton.Text = "تشغيل";
            _clockButton.Enabled = false;
            _clockButton.SetTextColor(Color.ParseColor("#38342A"));
            _clockButton.Click += delegate { ToggleClock(); };
            bar.AddView(_clockButton);

            _status = new TextView(this);
            _status.SetTextColor(Color.ParseColor("#38342A"));
            _status.TextSize = 15f;
            _status.Gravity = GravityFlags.CenterVertical;
            _status.LayoutParameters = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f);
            _status.Text = "1936";
            bar.AddView(_status);

            _root.AddView(bar, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.WrapContent));
            SetContentView(_root);

            _handler = new Handler(Looper.MainLooper);
            _ticker = new Java.Lang.Runnable(Tick);
        }

        private void LoadWorld()
        {
            byte[] bytes;
            using (Stream stream = Assets.Open(MapAsset))
            using (MemoryStream memory = new MemoryStream())
            {
                stream.CopyTo(memory);
                bytes = memory.ToArray();
            }
            Log.Info(Tag, "map bytes: " + bytes.Length);

            ProvinceMap map = ProvinceMap.FromBytes(bytes);
            Log.Info(Tag, "provinces: " + map.ProvinceCount);

            Simulation simulation = Simulation.CreateNew(map, 1936UL, new SimulationConfig(), 1);
            Log.Info(Tag, "world built at tick " + simulation.World.Tick);

            RunOnUiThread(delegate
            {
                try
                {
                    _simulation = simulation;
                    _mapView = new MapView(this, simulation, map);
                    _mapView.ProvinceTapped += OnProvinceTapped;
                    _root.RemoveViewAt(0);
                    _root.AddView(_mapView, 0, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, 0, 1f));
                    _clockButton.Enabled = true;
                    _status.Text = ArabicText.DateAt(0) + "  |  " + ArabicText.Digits(map.ProvinceCount) + " ولاية";
                }
                catch (Exception ex)
                {
                    ShowError("BuildMapView", ex);
                }
            });
        }

        private void ShowError(string stage, Exception exception)
        {
            string text = stage + "\n" + Describe(exception);
            Log.Error(Tag, text);
            try
            {
                string path = System.IO.Path.Combine(FilesDir.AbsolutePath, "last-error.txt");
                File.WriteAllText(path, text);
            }
            catch
            {
                // reporting must never itself throw
            }

            RunOnUiThread(delegate
            {
                try
                {
                    ScrollView scroll = new ScrollView(this);
                    scroll.SetBackgroundColor(Color.ParseColor("#F6EEDC"));
                    TextView view = new TextView(this);
                    view.Text = text;
                    view.TextSize = 13f;
                    view.SetTextColor(Color.ParseColor("#A8442F"));
                    view.SetPadding(24, 24, 24, 24);
                    scroll.AddView(view);
                    SetContentView(scroll);
                }
                catch
                {
                    // nothing left to do
                }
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

        private void ToggleClock()
        {
            if (_simulation == null) return;
            _running = !_running;
            _clockButton.Text = _running ? "إيقاف" : "تشغيل";
            _handler.RemoveCallbacks(_ticker);
            if (_running) _handler.PostDelayed(_ticker, 400);
        }

        private void Tick()
        {
            if (!_running || _simulation == null) return;
            try
            {
                _simulation.AdvanceOneTick();
                var world = _simulation.World;
                var nation = world.Nation(world.PlayerNation);
                _status.Text = ArabicText.DateAt(world.Tick) + "  |  " + (nation != null ? nation.NameArabic : "");
                if (_mapView != null) _mapView.Invalidate();
            }
            catch (Exception ex)
            {
                ShowError("Tick", ex);
                return;
            }
            if (_running) _handler.PostDelayed(_ticker, 400);
        }

        private void OnProvinceTapped(int provinceId)
        {
            if (provinceId < 0 || _simulation == null) return;
            _simulation.Apply(SimCommand.Select(_simulation.World.PlayerNation, provinceId, _simulation.World.Tick));
            if (_mapView != null) _mapView.Invalidate();
        }
    }
}
