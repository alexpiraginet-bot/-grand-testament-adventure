using System;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

[assembly: System.Reflection.AssemblyTitle("Grand Testament Adventure")]
[assembly: System.Reflection.AssemblyProduct("Grand Testament Adventure • Cafarnaum")]

namespace Cafarnaum
{
    internal sealed class GameWindow : Form
    {
        private const string Host = "cafarnaum.example";
        private const string Origin = "https://" + Host;
        private const string Page = Origin + "/index.html";
        private const string Blob = "blob:" + Origin + "/";
        private static readonly string Root = AppDomain.CurrentDomain.BaseDirectory;
        private static readonly string Checks = Path.Combine(Root, "checks");
        private static readonly string ProbeLog = Path.Combine(Checks, "probe.log");
        private static readonly object LogLock = new object();

        // A playtest build is portable. Its saved game follows the compiled
        // identifier even if the player moves or renames the install folder.
#if PLAYTEST
        private const string Profile = "Cafarnaum.Teste-" + Playtest.Id;
        private const string TitleSuffix = "  •  Teste " + Playtest.Id;
#else
        private const string Profile = "Cafarnaum";
        private const string TitleSuffix = "";
#endif

        private readonly bool probe;
        private readonly WebView2 view = new WebView2();
        private CoreWebView2 web;
        private CoreWebView2SharedBuffer mapping;
        private IntPtr memory;
        private LocalFrames frames;
        private bool closing, capturing, fullscreen;
        private readonly bool prefetch;
        private int nextOffset;
        private string pair;
        private FormWindowState priorState;
        private Rectangle priorBounds;

        [DllImport("user32.dll")]
        private static extern bool SetProcessDpiAwarenessContext(IntPtr context);

        [STAThread]
        private static int Main(string[] args)
        {
            bool wide = args.Length == 1 && args[0] == "--probe-wide";
            bool probe = wide || (args.Length == 1 && args[0] == "--probe");
            if (args.Length > 0 && !probe) return 2;
            try
            {
                if (probe)
                {
                    Directory.CreateDirectory(Checks);
                    File.WriteAllText(ProbeLog, "Cafarnaum " + DateTime.UtcNow.ToString("o") + "\r\n");
                }
                SetProcessDpiAwarenessContext(new IntPtr(-4)); // Per-monitor DPI awareness v2.
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                using (var window = new GameWindow(probe, wide)) Application.Run(window);
                return Environment.ExitCode;
            }
            catch (Exception ex)
            {
                if (probe) WriteLog(ex.ToString());
                else MessageBox.Show("Verifique a instalação do WebView2 e os arquivos do jogo.",
                    "Cafarnaum", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return 1;
            }
        }

        private GameWindow(bool diagnostic, bool wide)
        {
            probe = diagnostic;
            // The normal window pipelines copies across two slots. Only a
            // controlled diagnostic run can request the single-slot baseline.
            prefetch = !probe || !File.Exists(Path.Combine(Checks, "prefetch.off"));
            Text = "Grand Testament Adventure  •  Cafarnaum" + TitleSuffix;
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            BackColor = Color.FromArgb(16, 27, 27);
            AutoScaleMode = AutoScaleMode.None;
            if (probe)
            {
                FormBorderStyle = FormBorderStyle.None;
                ShowInTaskbar = false;
                StartPosition = FormStartPosition.Manual;
                // Keep the 16:9 benchmark repeatable and exercise the user's
                // maximized ultrawide window separately, without taking focus.
                Size = wide ? new Size(3440, 1369) : new Size(1920, 1080);
                Location = new Point(SystemInformation.VirtualScreen.Left - Width - 100, 0);
            }
            else
            {
                MinimumSize = new Size(854, 480);
                StartPosition = FormStartPosition.CenterScreen;
                ClientSize = new Size(1280, 720);
                WindowState = FormWindowState.Maximized;
            }
            view.Dock = DockStyle.Fill;
            view.DefaultBackgroundColor = BackColor;
            view.AllowExternalDrop = false;
            Controls.Add(view);
            Shown += Launch;
            FormClosing += (s, e) => { closing = true; ReleaseFrames(); };
        }

        protected override bool ShowWithoutActivation { get { return probe; } }
        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams p = base.CreateParams;
                if (probe) p.ExStyle |= 0x08000000; // WS_EX_NOACTIVATE
                return p;
            }
        }

        private static void WriteLog(string text)
        {
            try
            {
                lock (LogLock)
                {
                    if (new FileInfo(ProbeLog).Length < 4194304)
                        File.AppendAllText(ProbeLog, text + "\r\n", new UTF8Encoding(false));
                }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }

        private void Fail(string reason)
        {
            if (closing) return;
            Environment.ExitCode = 1;
            if (probe) WriteLog("ERRO " + reason);
            else MessageBox.Show(this, "Não foi possível abrir Cafarnaum. Verifique o WebView2 e a pasta jogo.",
                Text, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            Close();
        }

        private async void Launch(object sender, EventArgs args)
        {
            try
            {
                string dist = Path.Combine(Root, "jogo", "dist");
                if (!File.Exists(Path.Combine(dist, "index.html"))) throw new FileNotFoundException("jogo/dist");
                if (probe) ArmProbeDeadline();
                string profile = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "GrandTestamentAdventure", probe ? Profile + ".Probe" : Profile);
                if (probe) WriteLog("Perfil " + Path.GetFileName(profile));
                var options = new CoreWebView2EnvironmentOptions();
                if (probe) options.AdditionalBrowserArguments = "--disable-backgrounding-occluded-windows " +
                    "--disable-renderer-backgrounding --disable-background-timer-throttling " +
                    "--disable-features=CalculateNativeWinOcclusion --force-device-scale-factor=1";
                var environment = await CoreWebView2Environment.CreateAsync(null, profile, options);
                if (closing) return;
                await view.EnsureCoreWebView2Async(environment);
                if (closing) return;
                web = view.CoreWebView2;
                web.SetVirtualHostNameToFolderMapping(Host, dist, CoreWebView2HostResourceAccessKind.Deny);
                RestrictView();
                web.IsMuted = probe;
                web.NavigationCompleted += Loaded;
                web.WebMessageReceived += Receive;
                web.ProcessFailed += (s, e) => {
                    var kind = e.ProcessFailedKind;
                    if (probe) WriteLog("WebView2 " + kind);
                    if (kind == CoreWebView2ProcessFailedKind.BrowserProcessExited ||
                        kind == CoreWebView2ProcessFailedKind.RenderProcessExited)
                        BeginInvoke(new Action(() => Fail(kind.ToString())));
                };
                if (probe)
                {
                    WriteLog("WebView2 " + environment.BrowserVersionString);
                    await web.AddScriptToExecuteOnDocumentCreatedAsync(
                        "const qaError=s=>chrome.webview.postMessage('qa:log:ERRO JS '+String(s));" +
                        "addEventListener('error',e=>qaError(e.message+' '+e.filename+':'+e.lineno));" +
                        "addEventListener('unhandledrejection',e=>qaError(e.reason));");
                }
                else
                {
                    await web.AddScriptToExecuteOnDocumentCreatedAsync(
                        "addEventListener('keydown',e=>{if(e.key==='F11'&&!e.repeat&&!e.altKey&&!e.ctrlKey){" +
                        "e.preventDefault();chrome.webview.postMessage('ui:fullscreen')}},true);");
                }
                // A portable copy has no local worker. It keeps the desktop
                // renderer and resolution picker without requesting a frame.
                // LocalFrames still verifies the module digest before use.
                bool hasWorker = LocalFrames.Installed(Path.Combine(Root, "Neural"));
                if (!closing) web.Navigate(Page + (probe ? "?debug&probe" : "") +
                    (hasWorker ? "#nr=auto.shared" : "#view=auto.native"));
            }
            catch (Exception ex) { Fail(ex.ToString()); }
        }

        private async void ArmProbeDeadline()
        {
            await Task.Delay(TimeSpan.FromMinutes(12));
            if (!closing) Fail("Tempo do ensaio esgotado.");
        }

        private void RestrictView()
        {
            web.Settings.AreHostObjectsAllowed = false;
            web.Settings.AreDevToolsEnabled = false;
            web.Settings.AreDefaultContextMenusEnabled = false;
            web.Settings.AreBrowserAcceleratorKeysEnabled = false;
            web.Settings.IsStatusBarEnabled = false;
            web.Settings.IsZoomControlEnabled = false;
            web.Settings.IsWebMessageEnabled = true;
            web.NavigationStarting += (s, e) => {
                if (!IsGame(e.Uri)) e.Cancel = true;
                else ReleaseFrames();
            };
            web.FrameNavigationStarting += (s, e) => { e.Cancel = true; };
            web.PermissionRequested += (s, e) => { e.State = CoreWebView2PermissionState.Deny; };
            web.AddWebResourceRequestedFilter("*", CoreWebView2WebResourceContext.All,
                CoreWebView2WebResourceRequestSourceKinds.All);
            web.WebResourceRequested += (s, e) => {
                string url = e.Request.Uri;
                if ((url.StartsWith(Origin + "/", StringComparison.Ordinal) &&
                    (e.Request.Method == "GET" || e.Request.Method == "HEAD")) ||
                    url.StartsWith(Blob, StringComparison.Ordinal) || url.StartsWith("data:", StringComparison.Ordinal)) return;
                e.Response = web.Environment.CreateWebResourceResponse(null, 403, "Offline", "Content-Length: 0");
            };
            web.DownloadStarting += (s, e) => {
                // Only the existing photo mode may offer a PNG through the browser.
                e.Cancel = !e.DownloadOperation.Uri.StartsWith(Blob, StringComparison.Ordinal) ||
                    !Regex.IsMatch(Path.GetFileName(e.ResultFilePath), @"^Cafarnaum-\d+\.png$");
            };
            web.NewWindowRequested += (s, e) => {
                e.Handled = true;
                if (probe || !e.IsUserInitiated) return;
                Uri link;
                if (!Uri.TryCreate(e.Uri, UriKind.Absolute, out link) || link.Scheme != "https" ||
                    link.UserInfo.Length != 0 || !link.IsDefaultPort) return;
                switch (link.Host)
                {
                    case "github.com": case "polyhaven.com": case "creativecommons.org":
                    case "developers.openai.com": case "freesound.org": case "cmc-terrasanta.com":
                        try { Process.Start(new ProcessStartInfo(link.AbsoluteUri) { UseShellExecute = true }); }
                        catch (System.ComponentModel.Win32Exception) { }
                        break;
                }
            };
        }

        private static bool IsGame(string url)
        {
            Uri uri;
            return Uri.TryCreate(url, UriKind.Absolute, out uri) && uri.Scheme == "https" &&
                uri.Host == Host && uri.IsDefaultPort && uri.UserInfo.Length == 0 &&
                (uri.AbsolutePath == "/index.html" || uri.AbsolutePath == "/templo.html");
        }

        private async void Loaded(object sender, CoreWebView2NavigationCompletedEventArgs e)
        {
            if (closing) return;
            if (!e.IsSuccess) { Fail(e.WebErrorStatus.ToString()); return; }
            if (!probe) { view.Focus(); return; }
            try
            {
                if (!IsGame(web.Source)) throw new InvalidOperationException("Página inválida.");
                string script = File.ReadAllText(Path.Combine(Checks, "probe.js"));
                WriteLog("Página local carregada");
                await web.ExecuteScriptAsync(script);
            }
            catch (Exception ex) { Fail(ex.ToString()); }
        }

        private void Fullscreen()
        {
            if (fullscreen)
            {
                FormBorderStyle = FormBorderStyle.Sizable;
                Bounds = priorBounds;
                WindowState = priorState;
            }
            else
            {
                priorState = WindowState;
                priorBounds = priorState == FormWindowState.Normal ? Bounds : RestoreBounds;
                Rectangle screen = Screen.FromControl(this).Bounds;
                WindowState = FormWindowState.Normal;
                FormBorderStyle = FormBorderStyle.None;
                Bounds = screen;
            }
            fullscreen = !fullscreen;
        }

        private void ReleaseFrames()
        {
            pair = null;
            if (frames != null) { frames.Dispose(); frames = null; }
            memory = IntPtr.Zero;
            if (mapping != null) { mapping.Dispose(); mapping = null; }
        }

        private async void Receive(object sender, CoreWebView2WebMessageReceivedEventArgs args)
        {
            if (closing || !IsGame(args.Source) || !IsGame(web.Source)) return;
            string command;
            try { command = args.TryGetWebMessageAsString(); }
            catch (ArgumentException) { return; }
            if (command == null || command.Length > 65536) return;
            if (probe && command.StartsWith("qa:", StringComparison.Ordinal)) { ProbeCommand(command); return; }
            if (!probe && command == "ui:fullscreen") { Fullscreen(); return; }

            LocalFrames active = frames;
            try
            {
                if (active == null && (command == "nr:open" || command == "nr:open:720" || command == "nr:open:1440"))
                {
                    // No free-form process arguments or dimensions from the renderer.
                    int height = command == "nr:open:1440" ? 1440 : command == "nr:open:720" ? 720 : 1080;
                    active = frames = new LocalFrames(Path.Combine(Root, "Neural"), probe ? (Action<string>)WriteLog : null, height);
                    nextOffset = 0;
                    ulong bytes = (ulong)active.Capacity * (prefetch ? 2UL : 1UL);
                    mapping = web.Environment.CreateSharedBuffer(bytes);
                    memory = mapping.Buffer;
                    if (memory == IntPtr.Zero || mapping.Size != bytes)
                        throw new InvalidDataException("Memória da janela incompatível.");
                    web.PostSharedBufferToScript(mapping, CoreWebView2SharedBufferAccess.ReadWrite, null);
                    if (probe) WriteLog("Buffer " + mapping.Size);
                }
                else if (active != null && (command == "nr:2" || command == "nr:3"))
                {
                    // Script and host alternate the two slots on every request.
                    IntPtr slot = IntPtr.Add(memory, nextOffset);
                    if (prefetch) nextOffset = active.Capacity - nextOffset;
                    byte[] evidence = null;
                    if (probe && pair != null)
                    {
                        evidence = new byte[active.Channel];
                        Marshal.Copy(IntPtr.Add(slot, 16), evidence, 0, evidence.Length);
                    }
                    double ms = await active.RenderAsync(slot, command[3] == '3' ? (byte)3 : (byte)2);
                    if (closing || active != frames) return;
                    if (evidence != null)
                    {
                        // Before the page hears of it, so the slot still holds this answer.
                        var reply = new byte[16 + active.Channel];
                        Marshal.Copy(slot, reply, 0, reply.Length);
                        SavePair(evidence, BitConverter.ToUInt32(reply, 8) == 1 ? reply : null);
                    }
                    web.PostWebMessageAsString("nr:done:" + ms.ToString("F3", CultureInfo.InvariantCulture));
                }
            }
            catch (Exception ex)
            {
                if (closing || active != frames) return;
                if (probe) WriteLog("NR " + ex);
                ReleaseFrames();
                web.PostWebMessageAsString("nr:error:Confira o módulo neural local.");
            }
        }

        private void SavePair(byte[] source, byte[] reply)
        {
            if (!probe || reply == null || pair == null) return;
            string prefix = Path.Combine(Checks, pair);
            File.WriteAllBytes(prefix + "-A.rgba", source);
            using (var target = File.Create(prefix + "-B.rgba"))
                target.Write(reply, 16, source.Length);
            using (var header = File.Create(prefix + "-header.bin")) header.Write(reply, 0, 16);
            WriteLog(String.Format(CultureInfo.InvariantCulture,
                "PAIR {0} magic=0x{1:x8} index={2} status={3} serviceUs={4}", pair,
                BitConverter.ToUInt32(reply, 0), BitConverter.ToUInt32(reply, 4),
                BitConverter.ToUInt32(reply, 8), BitConverter.ToUInt32(reply, 12)));
            web.PostWebMessageAsString("qa:paired:" + pair);
            pair = null;
        }

        private async void ProbeCommand(string command)
        {
            try
            {
                if (command.StartsWith("qa:log:", StringComparison.Ordinal)) WriteLog(command.Substring(7));
                else if (command == "qa:exit") { WriteLog("FIM"); BeginInvoke(new Action(Close)); }
                else if (!capturing && Regex.IsMatch(command, @"\Aqa:(?:shot|pair):[A-Za-z0-9_-]{1,64}\z"))
                {
                    string name = command.Substring(8);
                    if (Regex.IsMatch(name, @"^(con|prn|aux|nul|com\d|lpt\d)$", RegexOptions.IgnoreCase)) return;
                    if (command.StartsWith("qa:pair:", StringComparison.Ordinal))
                    {
                        if (pair == null) pair = name;
                        return;
                    }
                    capturing = true;
                    try
                    {
                        using (FileStream shot = File.Create(Path.Combine(Checks, name + ".png")))
                            await web.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png, shot);
                        if (!closing) web.PostWebMessageAsString("qa:saved:" + name);
                    }
                    finally { capturing = false; }
                }
            }
            catch (Exception ex) { Fail(ex.ToString()); }
        }
    }
}
