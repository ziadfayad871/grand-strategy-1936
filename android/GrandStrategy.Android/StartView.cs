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
    /// <summary>The start screen: pick the era, then pick the nation you play from the ones that hold territory
    /// in that era's map. Each nation shows its real flag and how many provinces it starts with.</summary>
    public class StartView : FrameLayout
    {
        public event Action<ProvinceMap, byte> NationChosen;
        public event Action SharedRequested;

        private readonly string[] _eraLabels;
        private readonly ProvinceMap[] _maps;
        private int _era;
        private TextView _title;
        private LinearLayout _list;
        private TextView[] _eraButtons;

        public StartView(Context context, string[] eraLabels, ProvinceMap[] maps) : base(context)
        {
            _eraLabels = eraLabels;
            _maps = maps;
            SetBackgroundColor(UiTheme.Paper);

            LinearLayout column = new LinearLayout(context) { Orientation = Orientation.Vertical };
            column.SetPadding(36, 40, 36, 24);

            _title = UiTheme.Label(context, "", 44f, UiTheme.Ink);
            _title.Gravity = GravityFlags.Center;
            column.AddView(_title);

            TextView subtitle = UiTheme.Label(context, "اختار الدولة اللي هتلعب بيها", 18f, UiTheme.Ink);
            subtitle.Gravity = GravityFlags.Center;
            subtitle.SetPadding(0, 6, 0, 14);
            column.AddView(subtitle);

            LinearLayout eraRow = new LinearLayout(context) { Orientation = Orientation.Horizontal };
            _eraButtons = new TextView[_eraLabels.Length];
            for (int i = 0; i < _eraLabels.Length; i++)
            {
                int index = i;
                TextView button = UiTheme.Button(context, _eraLabels[i], UiTheme.Ink);
                button.SetPadding(28, 10, 28, 10);
                button.Click += delegate { SelectEra(index); };
                LinearLayout.LayoutParams buttonParams = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f);
                buttonParams.RightMargin = 10;
                eraRow.AddView(button, buttonParams);
                _eraButtons[i] = button;
            }
            column.AddView(eraRow);

            TextView sharedRow = UiTheme.Button(context, "عالم مشترك على سيرفر", UiTheme.Ink);
            sharedRow.SetPadding(24, 18, 24, 18);
            sharedRow.Click += delegate
            {
                Action handler = SharedRequested;
                if (handler != null) handler();
            };
            LinearLayout.LayoutParams sharedParams = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.WrapContent);
            sharedParams.TopMargin = 14;
            sharedParams.BottomMargin = 14;
            column.AddView(sharedRow, sharedParams);

            ScrollView scroll = new ScrollView(context);
            _list = new LinearLayout(context) { Orientation = Orientation.Vertical };
            scroll.AddView(_list);
            column.AddView(scroll, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, 0, 1f));
            AddView(column, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.MatchParent));

            SelectEra(0);
        }

        private void SelectEra(int era)
        {
            if (era < 0 || era >= _maps.Length) return;
            _era = era;
            for (int i = 0; i < _eraButtons.Length; i++)
            {
                bool active = i == era;
                _eraButtons[i].Background = UiTheme.Panel(active ? UiTheme.Gold : UiTheme.Paper, UiTheme.Ink, 10f, active ? 3f : 2f);
                _eraButtons[i].Alpha = active ? 1f : 0.75f;
            }
            _title.Text = _eraLabels[era];
            BuildList();
        }

        private void BuildList()
        {
            Context context = Context;
            ProvinceMap map = _maps[_era];
            _list.RemoveAllViews();
            int[] counts = map.CountProvincesPerNation();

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

                LinearLayout row = new LinearLayout(context) { Orientation = Orientation.Horizontal };
                row.SetGravity(GravityFlags.CenterVertical);
                row.SetPadding(20, 12, 20, 12);
                row.Background = UiTheme.Panel(UiTheme.Paper, Color.Argb(60, 0x38, 0x34, 0x2A), 8f, 1f);
                row.Clickable = true;

                row.AddView(UiTheme.FlagView(context, nation.Tag, 44, 30));

                TextView label = UiTheme.Label(context,
                    (nation.NameArabic ?? nation.Name ?? nation.Tag) + "   ·   " + ArabicText.Digits(counts[id]) + " ولاية",
                    17f, UiTheme.Ink);
                label.TextDirection = TextDirection.Rtl;
                label.SetPadding(18, 0, 0, 0);
                LinearLayout.LayoutParams labelParams = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WrapContent, 1f);
                row.AddView(label, labelParams);

                row.Click += delegate
                {
                    Action<ProvinceMap, byte> handler = NationChosen;
                    if (handler != null) handler(map, id);
                };

                LinearLayout.LayoutParams rowParams = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MatchParent, ViewGroup.LayoutParams.WrapContent);
                rowParams.BottomMargin = 8;
                _list.AddView(row, rowParams);
            }
        }
    }
}
