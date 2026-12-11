using System;
using Path = Android.Graphics.Path;
using Android.Content;
using Android.Graphics;
using Android.Views;
using GrandStrategy.Sim.Engine;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Narrative;
using GrandStrategy.Sim.World;

namespace GrandStrategy.Android
{
    /// <summary>
    /// Draws the 1936 province map from the committed binary data. The whole map is rasterised once into a
    /// bitmap and pan/zoom only moves that bitmap, so a mid-range phone never re-tessellates 4,576 outlines.
    /// </summary>
    public class MapView : View
    {
        public event Action<int> ProvinceTapped;
        public event Action<int> ArmyTapped;

        /// <summary>The army the player has selected, -1 when none. The view draws a ring around it.</summary>
        public int SelectedArmyId = -1;

        private readonly Simulation _simulation;
        private readonly ProvinceMap _map;
        private Bitmap _cache;
        private const int BitmapWidth = 1600;
        private readonly int _bitmapHeight;
        private readonly float _lonRange, _latRange;
        private float _scale = 1f;
        private float _offsetX, _offsetY;
        private readonly ScaleGestureDetector _scaleDetector;
        private readonly GestureDetector _gestureDetector;
        private readonly Paint _bitmapPaint = new Paint(PaintFlags.FilterBitmap);
        private readonly Paint _panelPaint = new Paint(PaintFlags.AntiAlias);
        private readonly Paint _textPaint = new Paint(PaintFlags.AntiAlias);
        private readonly Paint _accentPaint = new Paint(PaintFlags.AntiAlias);
        private readonly int _paper = Color.ParseColor("#F6EEDC");
        private readonly int _ink = Color.ParseColor("#38342A");
        private readonly int _selected = Color.ParseColor("#D9A33C");

        public MapView(Context context, Simulation simulation, ProvinceMap map) : base(context)
        {
            _simulation = simulation;
            _map = map;
            _lonRange = Math.Max(1f, map.MaxLon - map.MinLon);
            _latRange = Math.Max(1f, map.MaxLat - map.MinLat);
            _bitmapHeight = (int)(BitmapWidth * (_latRange / _lonRange));

            _scaleDetector = new ScaleGestureDetector(context, new ScaleListener(this));
            _gestureDetector = new GestureDetector(context, new TapListener(this));

            _textPaint.Color = new Color(_ink);
            _textPaint.TextSize = 34f;
            _accentPaint.SetStyle(Paint.Style.Stroke);
            _accentPaint.Color = new Color(_selected);

            SetBackgroundColor(Color.ParseColor("#C6D6D5"));
            BuildCache();
        }

        private void BuildCache()
        {
            _cache = Bitmap.CreateBitmap(BitmapWidth, _bitmapHeight, Bitmap.Config.Argb8888);
            using (Canvas canvas = new Canvas(_cache))
            {
                canvas.DrawColor(new Color(_paper));
                Paint fill = new Paint(PaintFlags.AntiAlias);
                Paint stroke = new Paint(PaintFlags.AntiAlias) { StrokeWidth = 0.7f };
                stroke.SetStyle(Paint.Style.Stroke);
                stroke.Color = Color.Argb(90, 0x38, 0x34, 0x2A);

                for (int i = 0; i < _map.Provinces.Length; i++)
                {
                    ProvinceDefinition province = _map.Provinces[i];
                    if (province.AreaDeg2 < 0.02) continue;
                    Path path = BuildPath(province, false);
                    if (path == null) continue;
                    fill.Color = new Color(FillFor(province));
                    canvas.DrawPath(path, fill);
                    canvas.DrawPath(path, stroke);
                    path.Dispose();
                }
            }
        }

        /// <summary>The nation's own colour from the map data, muted toward the paper ground of the mockups.</summary>
        private int FillFor(ProvinceDefinition province)
        {
            byte ownerId = province.NationId;
            if (_simulation != null && province.Id < _simulation.World.Provinces.Length)
            {
                byte simulated = _simulation.World.Provinces[province.Id].Owner;
                if (simulated != 0) ownerId = simulated;
            }
            NationDefinition nation = _map.Nation(ownerId);
            if (nation == null || ownerId == ProvinceMap.NeutralNation) return unchecked((int)0xFFDCD2BC);
            int r = (nation.Red + 246 * 2) / 3;
            int g = (nation.Green + 238 * 2) / 3;
            int b = (nation.Blue + 220 * 2) / 3;
            return Color.Argb(255, r, g, b);
        }

        private Path BuildPath(ProvinceDefinition province, bool detailed)
        {
            Path path = new Path();
            bool any = false;
            for (int r = 0; r < province.RingStart.Length; r++)
            {
                int start = province.RingStart[r] * 2;
                int count = province.RingLength[r];
                if (count < 3) continue;
                if (!detailed && _scale < 1.6f && count < 8) continue;
                for (int i = 0; i < count; i++)
                {
                    float x = (province.Points[start + i * 2] - _map.MinLon) / _lonRange * BitmapWidth;
                    float y = (_map.MaxLat - province.Points[start + i * 2 + 1]) / _latRange * _bitmapHeight;
                    if (i == 0) path.MoveTo(x, y); else path.LineTo(x, y);
                }
                path.Close();
                any = true;
            }
            if (!any) { path.Dispose(); return null; }
            return path;
        }

        public override bool OnTouchEvent(MotionEvent e)
        {
            _scaleDetector.OnTouchEvent(e);
            _gestureDetector.OnTouchEvent(e);
            if (e.Action == MotionEventActions.Up || e.Action == MotionEventActions.Cancel)
            {
                Clamp();
                Invalidate();
            }
            return true;
        }

        internal void OnScale(float factor, float focusX, float focusY)
        {
            float newScale = Math.Max(1f, Math.Min(12f, _scale * factor));
            float ratio = newScale / _scale;
            _offsetX = focusX - (focusX - _offsetX) * ratio;
            _offsetY = focusY - (focusY - _offsetY) * ratio;
            _scale = newScale;
            Clamp();
            Invalidate();
        }

        internal void OnPan(float dx, float dy)
        {
            _offsetX += dx;
            _offsetY += dy;
            Clamp();
            Invalidate();
        }

        /// <summary>Screen position of a province centre under the current pan and zoom.</summary>
        private bool TryProject(int provinceId, out float x, out float y)
        {
            x = y = 0f;
            if (provinceId < 0 || provinceId >= _map.Provinces.Length) return false;
            ProvinceDefinition province = _map.Provinces[provinceId];
            float bx = (province.CenterLon - _map.MinLon) / _lonRange * BitmapWidth;
            float by = (_map.MaxLat - province.CenterLat) / _latRange * _bitmapHeight;
            x = _offsetX + bx * _scale;
            y = _offsetY + by * _scale;
            return true;
        }

        private int ArmyAt(float x, float y)
        {
            var armies = _simulation.World.Armies;
            for (int i = 0; i < armies.Count; i++)
            {
                float ax, ay;
                if (!TryProject(armies[i].ProvinceId, out ax, out ay)) continue;
                float dx = ax - x, dy = ay - y;
                if (dx * dx + dy * dy <= 48f * 48f) return armies[i].Id;
            }
            return -1;
        }

        internal void OnTap(float x, float y)
        {
            int armyId = ArmyAt(x, y);
            if (armyId >= 0)
            {
                Action<int> armyHandler = ArmyTapped;
                if (armyHandler != null) armyHandler(armyId);
                return;
            }
            float bx = (x - _offsetX) / _scale;
            float by = (y - _offsetY) / _scale;
            if (bx < 0 || by < 0 || bx > BitmapWidth || by > _bitmapHeight) return;
            double lon = _map.MinLon + bx / BitmapWidth * _lonRange;
            double lat = _map.MaxLat - by / _bitmapHeight * _latRange;
            int provinceId = _map.FindProvinceAt(lon, lat, 0.4);
            Action<int> handler = ProvinceTapped;
            if (handler != null) handler(provinceId);
        }

        private void Clamp()
        {
            float scaledWidth = BitmapWidth * _scale;
            float scaledHeight = _bitmapHeight * _scale;
            if (Width > 0)
            {
                _offsetX = Math.Min(0f, Math.Max(Width - scaledWidth, _offsetX));
                _offsetY = Math.Min(0f, Math.Max(Height - scaledHeight, _offsetY));
            }
        }

        /// <summary>Cover the view with the map and centre on a province, so the map is the whole screen.</summary>
        /// <summary>Rebuild the rasterised map after ownership changed (a shared world, or a peace deal).</summary>
        public void RefreshOwners()
        {
            if (_cache != null) _cache.Recycle();
            BuildCache();
            Invalidate();
        }

        public void FitToScreen(int provinceId)
        {
            if (Width <= 0 || Height <= 0) return;
            _scale = Math.Max(Width / (float)BitmapWidth, Height / (float)_bitmapHeight);
            _scale = Math.Max(1f, Math.Min(12f, _scale));
            CenterOn(provinceId);
        }

        public void CenterOn(int provinceId)
        {
            if (Width <= 0 || Height <= 0) return;
            ProvinceDefinition province = (provinceId >= 0 && provinceId < _map.Provinces.Length)
                ? _map.Provinces[provinceId]
                : _map.Provinces[0];
            float bx = (province.CenterLon - _map.MinLon) / _lonRange * BitmapWidth;
            float by = (_map.MaxLat - province.CenterLat) / _latRange * _bitmapHeight;
            _offsetX = Width / 2f - bx * _scale;
            _offsetY = Height / 2f - by * _scale;
            Clamp();
            Invalidate();
        }

        protected override void OnSizeChanged(int w, int h, int oldw, int oldh)
        {
            base.OnSizeChanged(w, h, oldw, oldh);
            if (_simulation != null)
            {
                int capital = _map.Nations.Length > _simulation.World.PlayerNation
                    ? _map.Nations[_simulation.World.PlayerNation].CapitalProvince
                    : 0;
                FitToScreen(capital);
            }
        }

        protected override void OnDraw(Canvas canvas)
        {
            base.OnDraw(canvas);
            if (_cache == null) return;
            RectF destination = new RectF(_offsetX, _offsetY, _offsetX + BitmapWidth * _scale, _offsetY + _bitmapHeight * _scale);
            canvas.DrawBitmap(_cache, null, destination, _bitmapPaint);

            DrawArmies(canvas);

            int selectedId = _simulation.World.SelectedProvince;
            if (selectedId >= 0 && selectedId < _map.Provinces.Length)
            {
                ProvinceDefinition province = _map.Provinces[selectedId];
                Path path = BuildPath(province, true);
                if (path != null)
                {
                    canvas.Save();
                    canvas.Translate(_offsetX, _offsetY);
                    canvas.Scale(_scale, _scale);
                    _accentPaint.StrokeWidth = 5f / _scale;
                    canvas.DrawPath(path, _accentPaint);
                    canvas.Restore();
                    path.Dispose();
                }
            }
        }

        private void DrawArmies(Canvas canvas)
        {
            Paint fill = new Paint(PaintFlags.AntiAlias);
            Paint ring = new Paint(PaintFlags.AntiAlias) { StrokeWidth = 3f };
            ring.SetStyle(Paint.Style.Stroke);
            ring.Color = new Color(_ink);
            Paint label = new Paint(PaintFlags.AntiAlias);
            label.TextSize = 26f;
            label.TextAlign = Paint.Align.Center;
            label.Color = new Color(_ink);

            var armies = _simulation.World.Armies;
            for (int i = 0; i < armies.Count; i++)
            {
                Army army = armies[i];
                float x, y;
                if (!TryProject(army.ProvinceId, out x, out y)) continue;
                bool mine = army.Nation == _simulation.World.PlayerNation;
                fill.Color = mine ? new Color(_selected) : Color.ParseColor("#A8442F");
                canvas.DrawCircle(x, y, mine ? 20f : 16f, fill);
                canvas.DrawCircle(x, y, mine ? 20f : 16f, ring);
                label.TextSize = 24f;
                canvas.DrawText(ArabicText.Digits(army.Strength), x, y + 9f, label);
                if (army.Id == SelectedArmyId)
                {
                    _accentPaint.StrokeWidth = 4f;
                    canvas.DrawCircle(x, y, 30f, _accentPaint);
                }
            }
        }

        private sealed class ScaleListener : ScaleGestureDetector.SimpleOnScaleGestureListener
        {
            private readonly MapView _view;
            public ScaleListener(MapView view) { _view = view; }
            public override bool OnScale(ScaleGestureDetector detector)
            {
                _view.OnScale(detector.ScaleFactor, detector.FocusX, detector.FocusY);
                return true;
            }
        }

        private sealed class TapListener : GestureDetector.SimpleOnGestureListener
        {
            private readonly MapView _view;
            public TapListener(MapView view) { _view = view; }
            public override bool OnDown(MotionEvent e) { return true; }
            public override bool OnScroll(MotionEvent e1, MotionEvent e2, float distanceX, float distanceY)
            {
                _view.OnPan(-distanceX, -distanceY);
                return true;
            }
            public override bool OnSingleTapUp(MotionEvent e)
            {
                _view.OnTap(e.GetX(), e.GetY());
                return true;
            }
        }
    }
}
