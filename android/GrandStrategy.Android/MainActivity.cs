using System;
using System.Collections.Generic;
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
    // Landscape only: the map and the two side drawers need the width, and a rotation mid-game would throw away
    // the fit scale and the pan position the player had set up.
    [Activity(Label = "IMPERIUM", MainLauncher = true, Theme = "@android:style/Theme.NoTitleBar.Fullscreen",
        ScreenOrientation = global::Android.Content.PM.ScreenOrientation.Landscape,
        ConfigurationChanges = global::Android.Content.PM.ConfigChanges.Orientation | global::Android.Content.PM.ConfigChanges.ScreenSize)]
    public class MainActivity : Activity
    {
        private const string Tag = "GS";
        private static readonly string[] MapAssets = { "world-2026.gsmap", "world-1936.gsmap" };
        // The page is served from a virtual https origin backed by the APK's assets, exactly like
        // androidx.webkit's WebViewAssetLoader does. A page loaded from file:///android_asset/ cannot fetch its
        // own files: fetch, XHR and some font loads are blocked, which emptied the start screen on the phone.
        private const string AssetHost = "appassets.androidplatform.net";
        private const string AssetPrefix = "/assets/";
        private const string PageUrl = "https://" + AssetHost + AssetPrefix + "web/index.html";
        private const string SaveFile = "campaign.save";

        private WebView _web;
        private GameBridge _bridge;
        private TextView _startup;
        private bool _ready;
        private string _provider = "WebView: provider not yet available";
        private string DiagnosticTitle => _provider + " | Android " + Build.VERSION.Release + " | IMPERIUM 1.131.0\n";
        private string _stage = "Android activity";

        private void StartupFailure(string message)
        {
            RunOnUiThread(() =>
            {
                if (IsFinishing || _startup == null) return;
                _startup.Text = DiagnosticTitle + "\n" + message;
                _startup.Visibility = global::Android.Views.ViewStates.Visible;
                _startup.BringToFront();
            });
        }

        protected override void OnCreate(Bundle savedInstanceState)
        {
            base.OnCreate(savedInstanceState);
            AppDomain.CurrentDomain.UnhandledException += delegate (object sender, UnhandledExceptionEventArgs args)
            {
                RunOnUiThread(() => ShowError("AppDomain", args.ExceptionObject as Exception));
            };

            try
            {
                var root = new FrameLayout(this);
                _startup = new TextView(this) { Text = DiagnosticTitle + "جاري فتح اللعبة…", TextSize = 16 };
                _startup.SetTextColor(Color.White);
                _startup.SetBackgroundColor(Color.ParseColor("#182334"));
                _startup.SetPadding(30, 24, 30, 20);
                _startup.LayoutDirection = global::Android.Views.LayoutDirection.Ltr;
                _startup.Visibility = global::Android.Views.ViewStates.Invisible;
                root.AddView(_startup, new FrameLayout.LayoutParams(-1, -2));
                SetContentView(root);
                _stage = "Reading bundled maps";
                Dictionary<string, byte[]> maps = new Dictionary<string, byte[]>();
                foreach (string asset in MapAssets)
                {
                    using (Stream stream = Assets.Open(asset))
                    using (MemoryStream memory = new MemoryStream())
                    {
                        stream.CopyTo(memory);
                        maps[asset.Contains("1936") ? "1936" : "2026"] = memory.ToArray();
                    }
                }
                _bridge = new GameBridge(maps["2026"]);

                _stage = "Creating WebView";
                _web = new WebView(this);
                if (Build.VERSION.SdkInt >= BuildVersionCodes.O)
                {
                    var provider = WebView.CurrentWebViewPackage;
                    if (provider != null) _provider = "WebView: " + provider.PackageName + " " + provider.VersionName;
                }
                else _provider = "WebView: see browser identifier below";
                _startup.Text = DiagnosticTitle + "Waiting for WebView page…";
                WebSettings settings = _web.Settings;
                settings.JavaScriptEnabled = true;
                settings.DomStorageEnabled = true;
                settings.AllowFileAccess = false;
                settings.AllowContentAccess = false;
                settings.LoadWithOverviewMode = false;
                settings.UseWideViewPort = false;
                settings.MediaPlaybackRequiresUserGesture = false;
                _web.SetBackgroundColor(Color.ParseColor("#F6EEDC"));
                _web.SetWebChromeClient(new ChromeLogger());
                _web.SetWebViewClient(new AssetLoader(this));
                _web.AddJavascriptInterface(new Bridge(this, _bridge, maps), "GSAndroid");
                root.AddView(_web, 0, new FrameLayout.LayoutParams(-1, -1));
                _stage = "Waiting for page scripts and start screen";
                _web.LoadUrl(PageUrl);
                new Handler(Looper.MainLooper).PostDelayed(() =>
                {
                    if (!_ready && !IsFinishing && _startup != null)
                        StartupFailure("Timeout: " + _stage);
                }, 12000);
            }
            catch (Exception ex)
            {
                if (_startup != null) StartupFailure(_stage + ": " + ex.GetType().Name + ": " + ex.Message);
                else ShowError("OnCreate", ex);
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

        /// <summary>Serves https://appassets.androidplatform.net/&lt;path&gt; out of the APK assets, so every relative
        /// URL in the page (scripts, styles, fonts, flags, JSON) resolves the way it does in a browser on a real
        /// origin instead of hitting the file:// restrictions.</summary>
        private class AssetLoader : WebViewClient
        {
            private readonly MainActivity _activity;

            public AssetLoader(MainActivity activity)
            {
                _activity = activity;
            }

            public override bool ShouldOverrideUrlLoading(WebView view, IWebResourceRequest request)
            {
                return request != null && request.IsForMainFrame;
            }

            public override bool OnRenderProcessGone(WebView view, RenderProcessGoneDetail detail)
            {
                _activity.StartupFailure("WebView renderer stopped (crash=" + detail.DidCrash() + ")");
                if (view.Parent is global::Android.Views.ViewGroup container) container.RemoveView(view);
                _activity._web = null;
                view.Destroy();
                return true;
            }

            public override WebResourceResponse ShouldInterceptRequest(WebView view, IWebResourceRequest request)
            {
                if (request == null || request.Url == null) return null;
                if (!string.Equals(request.Url.Host, AssetHost, StringComparison.OrdinalIgnoreCase)) return null;
                string urlPath = request.Url.Path ?? "";
                if (request.Url.Scheme != "https" || !urlPath.StartsWith(AssetPrefix, StringComparison.Ordinal))
                    return MissingAsset();
                string path = urlPath.Substring(AssetPrefix.Length);
                if (Array.Exists(path.Split('/'), part => part.Length == 0 || part == "." || part == ".." || part.Contains('\\')))
                    return MissingAsset();
                try
                {
                    string mime = MimeOf(path);
                    string charset = mime.StartsWith("text/", StringComparison.Ordinal) || mime == "application/javascript" || mime == "application/json" ? "UTF-8" : null;
                    var headers = new Dictionary<string, string>
                    {
                        ["Cache-Control"] = "no-store, no-cache, must-revalidate",
                        ["Pragma"] = "no-cache",
                        ["X-Content-Type-Options"] = "nosniff",
                        ["Content-Type"] = charset == null ? mime : mime + "; charset=" + charset
                    };
                    return new WebResourceResponse(mime, charset, 200, "OK", headers, _activity.Assets.Open(path));
                }
                catch (Exception error)
                {
                    Log.Warn(Tag, "asset missing: " + path + " (" + error.Message + ")");
                    if (path == "web/index.html" || path == "web/styles.css" || path == "web/assets/logo.png" || path.EndsWith(".js", StringComparison.Ordinal))
                        _activity.StartupFailure("Missing bundled asset: " + path);
                    return MissingAsset();
                }
            }

            private static WebResourceResponse MissingAsset() => new WebResourceResponse("text/plain", "UTF-8", 404,
                "Asset Not Found", new Dictionary<string, string>(), new MemoryStream(new byte[0]));

            private static string MimeOf(string path)
            {
                string lower = path.ToLowerInvariant();
                if (lower.EndsWith(".html", StringComparison.Ordinal)) return "text/html";
                if (lower.EndsWith(".css", StringComparison.Ordinal)) return "text/css";
                if (lower.EndsWith(".js", StringComparison.Ordinal)) return "application/javascript";
                if (lower.EndsWith(".json", StringComparison.Ordinal)) return "application/json";
                if (lower.EndsWith(".png", StringComparison.Ordinal)) return "image/png";
                if (lower.EndsWith(".woff2", StringComparison.Ordinal)) return "font/woff2";
                if (lower.EndsWith(".ttf", StringComparison.Ordinal)) return "font/ttf";
                if (lower.EndsWith(".gsmap", StringComparison.Ordinal)) return "application/octet-stream";
                return "application/octet-stream";
            }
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
        public class Bridge : Java.Lang.Object
        {
            private readonly MainActivity _activity;
            private readonly GameBridge _bridge;
            private readonly Dictionary<string, byte[]> _maps;

            public Bridge(MainActivity activity, GameBridge bridge, Dictionary<string, byte[]> maps)
            {
                _activity = activity;
                _bridge = bridge;
                _maps = maps;
            }

            /// <summary>
            /// The page's only door into the simulation. It is exported as well as marked JavascriptInterface:
            /// without the export the method is invisible to the WebView, the page's first call throws and the
            /// start screen renders empty, which is exactly what shipped in v1.1.0.
            /// </summary>
            [JavascriptInterface]
            [Java.Interop.Export("startupStatus")]
            public void startupStatus(string status)
            {
                _activity.RunOnUiThread(() =>
                {
                    _activity._ready = true;
                    if (!string.Equals(status, "ready", StringComparison.Ordinal))
                        _activity.StartupFailure(status?.Substring(0, Math.Min(status.Length, 500)) ?? "Unknown startup problem");
                });
            }

            [JavascriptInterface]
            [Java.Interop.Export("startCampaign")]
            public void startCampaign(string args)
            {
                _ = System.Threading.Tasks.Task.Run(() =>
                {
                    string response = call("newgame", args);
                    var encoded = Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(response));
                    _activity.RunOnUiThread(() =>
                    {
                        if (_activity.IsFinishing || _activity._web == null) return;
                        _activity._web.EvaluateJavascript("window.GSReceiveCampaign && window.GSReceiveCampaign('" + encoded + "')", null);
                    });
                });
            }

            [JavascriptInterface]
            [Java.Interop.Export("call")]
            public string call(string method, string args)
            {
                try
                {
                    string name = (method ?? "").Trim().ToLowerInvariant();
                    if (name == "newgame" && !string.IsNullOrEmpty(args))
                    {
                        if (args.Contains("1936") && _maps.ContainsKey("1936")) _bridge.UseMap(_maps["1936"]);
                        else if (_maps.ContainsKey("2026")) _bridge.UseMap(_maps["2026"]);
                    }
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
