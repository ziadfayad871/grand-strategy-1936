using Android.App;
using Android.OS;
using Android.Views;
using Android.Widget;
using Android.Graphics;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.Commands;

namespace GrandStrategy.Android
{
    [Activity(Label = "1936", MainLauncher = true, Theme = "@android:style/Theme.NoTitleBar", ScreenOrientation = global::Android.Content.PM.ScreenOrientation.Portrait)]
    public class MainActivity : Activity
    {
        private Simulation _simulation;
        private MapView _mapView;
        private TextView _status;
        private Button _clockButton;
        private bool _running;
        private Handler _handler;
        private Java.Lang.Runnable _ticker;

        protected override void OnCreate(Bundle savedInstanceState)
        {
            base.OnCreate(savedInstanceState);

            byte[] bytes;
            using (var stream = Assets.Open("world-1936.gsmap"))
            using (var memory = new System.IO.MemoryStream())
            {
                stream.CopyTo(memory);
                bytes = memory.ToArray();
            }

            ProvinceMap map = ProvinceMap.FromBytes(bytes);
            _simulation = Simulation.CreateNew(map, 1936UL, new SimulationConfig(), 1);

            _mapView = new MapView(this, _simulation, map);
            _mapView.ProvinceTapped += OnProvinceTapped;

            LinearLayout root = new LinearLayout(this) { Orientation = Orientation.Vertical };
            root.AddView(_mapView, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, 0, 1f));

            LinearLayout bar = new LinearLayout(this) { Orientation = Orientation.Horizontal };
            bar.SetBackgroundColor(Color.ParseColor("#F6EEDC"));
            bar.SetPadding(16, 10, 16, 10);

            _clockButton = new Button(this);
            _clockButton.Text = "تشغيل";
            _clockButton.SetTextColor(Color.ParseColor("#38342A"));
            _clockButton.Click += delegate { ToggleClock(); };
            bar.AddView(_clockButton);

            _status = new TextView(this);
            _status.SetTextColor(Color.ParseColor("#38342A"));
            _status.TextSize = 15f;
            _status.Gravity = GravityFlags.CenterVertical;
            _status.LayoutParameters = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f);
            _status.Text = ArabicText.DateAt(0) + "  |  " + ArabicText.Digits(map.ProvinceCount) + " ولاية";
            bar.AddView(_status);

            root.AddView(bar, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.WrapContent));
            SetContentView(root);

            _handler = new Handler(Looper.MainLooper);
            _ticker = new Java.Lang.Runnable(Tick);
        }

        private void ToggleClock()
        {
            _running = !_running;
            _clockButton.Text = _running ? "إيقاف" : "تشغيل";
            _handler.RemoveCallbacks(_ticker);
            if (_running) _handler.PostDelayed(_ticker, 400);
        }

        private void Tick()
        {
            if (!_running) return;
            _simulation.AdvanceOneTick();
            var world = _simulation.World;
            var nation = world.Nation(world.PlayerNation);
            _status.Text = ArabicText.DateAt(world.Tick) + "  |  " + (nation != null ? nation.NameArabic : "");
            if (_running) _handler.PostDelayed(_ticker, 400);
        }

        private void OnProvinceTapped(int provinceId)
        {
            if (provinceId < 0) return;
            _simulation.Apply(SimCommand.Select(_simulation.World.PlayerNation, provinceId, _simulation.World.Tick));
            _mapView.Invalidate();
        }
    }
}
