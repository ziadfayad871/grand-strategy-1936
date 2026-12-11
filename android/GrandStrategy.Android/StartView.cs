using System;
using System.Collections.Generic;
using Android.Content;
using Android.Graphics;
using Android.Views;
using Android.Widget;
using GrandStrategy.Sim.Map;
using GrandStrategy.Sim.Narrative;

namespace GrandStrategy.Android
{
    /// <summary>The start screen: pick the nation you play from the ones that actually hold territory in 1936.</summary>
    public class StartView : FrameLayout
    {
        public event Action<byte> NationChosen;
        public event Action SharedRequested;

        public StartView(Context context, ProvinceMap map) : base(context)
        {
            SetBackgroundColor(UiTheme.Paper);
            int[] counts = map.CountProvincesPerNation();

            LinearLayout column = new LinearLayout(context) { Orientation = Orientation.Vertical };
            column.SetPadding(36, 40, 36, 24);

            TextView title = UiTheme.Label(context, "١٩٣٦", 44f, UiTheme.Ink);
            title.Gravity = GravityFlags.Center;
            column.AddView(title);

            TextView subtitle = UiTheme.Label(context, "اختار الدولة اللي هتلعب بيها", 18f, UiTheme.Ink);
            subtitle.Gravity = GravityFlags.Center;
            subtitle.SetPadding(0, 6, 0, 18);
            column.AddView(subtitle);

            TextView sharedRow = UiTheme.Button(context, "عالم مشترك على سيرفر", UiTheme.Ink);
            sharedRow.SetPadding(24, 18, 24, 18);
            sharedRow.Click += delegate
            {
                Action handler = SharedRequested;
                if (handler != null) handler();
            };
            LinearLayout.LayoutParams sharedParams = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.WrapContent);
            sharedParams.BottomMargin = 14;
            column.AddView(sharedRow, sharedParams);

            ScrollView scroll = new ScrollView(context);
            LinearLayout list = new LinearLayout(context) { Orientation = Orientation.Vertical };

            List<NationDefinition> nations = new List<NationDefinition>();
            for (int i = 0; i < map.Nations.Length; i++)
            {
                if (counts[map.Nations[i].Id] > 0) nations.Add(map.Nations[i]);
            }
            nations.Sort((a, b) => counts[b.Id].CompareTo(counts[a.Id]));

            for (int i = 0; i < nations.Count; i++)
            {
                NationDefinition nation = nations[i];
                byte id = nation.Id;
                TextView row = new TextView(context);
                row.Text = (nation.NameArabic ?? nation.Name ?? nation.Tag) + "   ·   " + ArabicText.Digits(counts[id]) + " ولاية";
                row.TextSize = 17f;
                row.SetTextColor(UiTheme.Ink);
                row.Typeface = UiTheme.Face(context);
                row.TextDirection = TextDirection.Rtl;
                row.SetPadding(24, 22, 24, 22);
                row.Background = UiTheme.Panel(UiTheme.Paper, Color.Argb(60, 0x38, 0x34, 0x2A), 8f, 1f);
                row.Clickable = true;
                row.Click += delegate
                {
                    Action<byte> handler = NationChosen;
                    if (handler != null) handler(id);
                };
                LinearLayout.LayoutParams rowParams = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.WrapContent);
                rowParams.BottomMargin = 8;
                list.AddView(row, rowParams);
            }

            scroll.AddView(list);
            column.AddView(scroll, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, 0, 1f));
            AddView(column, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.MatchParent));
        }
    }
}
