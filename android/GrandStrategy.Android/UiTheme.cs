using System;
using Android.Content;
using Android.Graphics;
using Android.Graphics.Drawables;
using Android.Views;
using Android.Widget;

namespace GrandStrategy.Android
{
    /// <summary>The palette and controls from the approved mockups: paper ground, ink type, one gold accent.</summary>
    public static class UiTheme
    {
        public static readonly Color Paper = Color.ParseColor("#F6EEDC");
        public static readonly Color Ink = Color.ParseColor("#38342A");
        public static readonly Color Gold = Color.ParseColor("#D9A33C");
        public static readonly Color Warning = Color.ParseColor("#A8442F");
        public static readonly Color Sea = Color.ParseColor("#C6D6D5");
        public static readonly Color Sand = Color.ParseColor("#E2CD9A");

        private static Typeface _typeface;

        /// <summary>Cairo when the font file is packaged, otherwise the platform face.</summary>
        public static Typeface Face(Context context)
        {
            if (_typeface != null) return _typeface;
            try
            {
                _typeface = Typeface.CreateFromAsset(context.Assets, "fonts/Cairo-Regular.ttf");
            }
            catch
            {
                _typeface = Typeface.Default;
            }
            return _typeface;
        }

        public static GradientDrawable Panel(Color fill, Color stroke, float radius, float strokeWidth)
        {
            GradientDrawable drawable = new GradientDrawable();
            drawable.SetColor(fill);
            drawable.SetCornerRadius(radius);
            drawable.SetStroke((int)strokeWidth, stroke);
            return drawable;
        }

        public static TextView Button(Context context, string label, Color textColor)
        {
            TextView view = new TextView(context);
            view.Text = label;
            view.TextSize = 15f;
            view.SetTextColor(textColor);
            view.Typeface = Face(context);
            view.Gravity = GravityFlags.Center;
            view.SetPadding(28, 16, 28, 16);
            view.TextDirection = TextDirection.Rtl;
            view.Background = Panel(Paper, Ink, 10f, 2f);
            return view;
        }

        private static readonly System.Collections.Generic.Dictionary<string, Bitmap> FlagCache =
            new System.Collections.Generic.Dictionary<string, Bitmap>();

        /// <summary>The real modern flag shipped in data/flags, keyed by the nation's map tag. Null when a
        /// nation has no flag on file, so callers can just skip the image.</summary>
        public static Bitmap Flag(Context context, string tag)
        {
            if (string.IsNullOrEmpty(tag)) return null;
            Bitmap cached;
            if (FlagCache.TryGetValue(tag, out cached)) return cached;
            Bitmap bitmap = null;
            try
            {
                using (System.IO.Stream stream = context.Assets.Open("flags/" + tag.ToUpperInvariant() + ".png"))
                {
                    bitmap = BitmapFactory.DecodeStream(stream);
                }
            }
            catch
            {
                bitmap = null;
            }
            FlagCache[tag] = bitmap;
            return bitmap;
        }

        public static ImageView FlagView(Context context, string tag, int widthDp, int heightDp)
        {
            ImageView view = new ImageView(context);
            Bitmap bitmap = Flag(context, tag);
            if (bitmap != null) view.SetImageBitmap(bitmap);
            view.SetScaleType(ImageView.ScaleType.FitXy);
            view.SetPadding(0, 0, 0, 0);
            float density = context.Resources.DisplayMetrics.Density;
            view.LayoutParameters = new LinearLayout.LayoutParams((int)(widthDp * density), (int)(heightDp * density));
            return view;
        }

        public static void Enable(TextView button, bool enabled)
        {
            button.Enabled = enabled;
            button.Alpha = enabled ? 1f : 0.4f;
        }

        public static TextView Label(Context context, string text, float size, Color color)
        {
            TextView view = new TextView(context);
            view.Text = text;
            view.TextSize = size;
            view.SetTextColor(color);
            view.Typeface = Face(context);
            view.TextDirection = TextDirection.Rtl;
            return view;
        }
    }
}
