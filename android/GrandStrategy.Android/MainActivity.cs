using System;
using System.IO;
using Android.App;
using Android.Content;
using Android.Graphics;
using Path = System.IO.Path;
using Android.OS;
using Android.Util;
using Android.Webkit;
using Android.Widget;
using GrandStrategy.Presentation;

namespace GrandStrategy.Android
{
    /// <summary>
    /// The phone client is one web page in a WebView. The page draws the map, the HUD and the panels; every
    /// number and every order crosses the javascript bridge into the same C# simulation the tests run, so there
    /// is exactly one implementation of the game and one implementation of the UI.
    /// </summary>
    [Activity(Label = "Grand Strategy", MainLauncher = true, Theme = "@android:style/Theme.NoTitleBar.Fullscreen",
        ConfigurationChanges = global::Android.Content.PM.ConfigChanges.Orientation | global::Android.Content.PM.ConfigChanges.ScreenSize)]
    public class MainActivity : Activity
    {
        private const string Tag = "GS";
        private const string MapAsset = "world-2026.gsmap";
        private const string PageUrl = "file:///android_asset/web/index.html";
        private const string SaveFile = "campaign.save";

        private WebView _web;
        private GameBridge _bridge;

        protected override void OnCreate(Bundle savedInstanceState)
        {
            base.OnCreate(savedInstanceState);
            AppDomain.CurrentDomain.UnhandledException += delegate (object sender, UnhandledExceptionEventArgs args)
            {
                ShowError("AppDomain", args.ExceptionObject as Exception);
            };

            try
            {
                byte[] mapBytes;
                using (Stream stream = Assets.Open(MapAsset))
                using (MemoryStream memory = new MemoryStream())
                {
                    stream.CopyTo(memory);
                    mapBytes = memory.ToArray();
                }
                _bridge = new GameBridge(mapBytes);

                _web = new WebView(this);
                WebSettings settings = _web.Settings;
                settings.JavaScriptEnabled = true;
                settings.DomStorageEnabled = true;
                settings.AllowFileAccess = true;
                settings.LoadWithOverviewMode = false;
                settings.UseWideViewPort = false;
                settings.MediaPlaybackRequiresUserGesture = false;
                _web.SetBackgroundColor(Color.ParseColor("#F6EEDC"));
                _web.SetWebChromeClient(new ChromeLogger());
                _web.AddJavascriptInterface(new Bridge(this, _bridge), "GSAndroid");
                _web.LoadUrl(PageUrl);
                SetContentView(_web);
            }
            catch (Exception ex)
            {
                ShowError("OnCreate", ex);
            }
        }

        protected override void OnDestroy()
        {
            if (_web != null)
            {
                _web.RemoveJavascriptInterface("GSAndroid");
                _web.Destroy();
                _web = null;
            }
            base.OnDestroy();
        }

        private class ChromeLogger : WebChromeClient
        {
            public override bool OnConsoleMessage(ConsoleMessage message)
            {
                Log.Info(Tag, "page: " + message.Message() + " (" + message.LineNumber() + ")");
                return true;
            }
        }

        private void ShowError(string where, Exception exception)
        {
            string text = "مشكلة في التشغيل: " + where + "\n" + (exception == null ? "" : exception.ToString());
            Log.Error(Tag, text);
            TextView view = new TextView(this);
            view.Text = text;
            view.SetTextColor(Color.ParseColor("#A8442F"));
            view.SetBackgroundColor(Color.ParseColor("#F6EEDC"));
            view.TextSize = 13f;
            view.SetPadding(24, 60, 24, 24);
            SetContentView(view);
        }

        /// <summary>
        /// The javascript bridge. It is deliberately thin: parse nothing, decide nothing, hand the call to the
        /// simulation and give the answer back. The only thing it owns is where a save lives on the device.
        /// </summary>
        private class Bridge : Java.Lang.Object
        {
            private readonly MainActivity _activity;
            private readonly GameBridge _bridge;

            public Bridge(MainActivity activity, GameBridge bridge)
            {
                _activity = activity;
                _bridge = bridge;
            }

            [JavascriptInterface]
            public string call(string method, string args)
            {
                try
                {
                    string name = (method ?? "").Trim().ToLowerInvariant();
                    if (name == "load")
                    {
                        string path = System.IO.Path.Combine(_activity.FilesDir.AbsolutePath, SaveFile);
                        if (File.Exists(path) && _bridge.LoadFrom(File.ReadAllBytes(path))) return _bridge.Call("state", "{}");
                    }
                    string response = _bridge.Call(method, args);
                    if (name == "save")
                    {
                        try
                        {
                            File.WriteAllBytes(System.IO.Path.Combine(_activity.FilesDir.AbsolutePath, SaveFile), _bridge.LastSave);
                        }
                        catch (Exception ex)
                        {
                            Log.Warn(Tag, "could not write the save: " + ex.Message);
                        }
                    }
                    return response;
                }
                catch (Exception ex)
                {
                    Log.Error(Tag, "bridge " + method + ": " + ex);
                    return "{\"ok\":false,\"error\":\"" + ex.GetType().Name + "\"}";
                }
            }
        }
    }
}
