using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace GptNetFix
{
    internal static class Native
    {
        [DllImport("user32.dll")]
        internal static extern bool ReleaseCapture();
        [DllImport("user32.dll")]
        internal static extern IntPtr SendMessage(IntPtr hWnd, int msg, int wParam, int lParam);
        [DllImport("user32.dll")]
        internal static extern bool SetForegroundWindow(IntPtr hWnd);
        internal const int WM_NCLBUTTONDOWN = 0xA1;
        internal const int HTCAPTION = 0x2;
    }

    internal static class DrawingHelper
    {
        internal static GraphicsPath Rounded(Rectangle r, int radius)
        {
            int d = radius * 2;
            GraphicsPath p = new GraphicsPath();
            if (radius <= 0) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
    }

    internal sealed class StatusDot : Control
    {
        private Color _color = Color.FromArgb(251, 191, 36);
        public Color DotColor
        {
            get { return _color; }
            set { _color = value; Invalidate(); }
        }
        public StatusDot()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.Transparent;
            Size = new Size(26, 26);
            TabStop = false;
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (SolidBrush glow = new SolidBrush(Color.FromArgb(48, _color)))
                g.FillEllipse(glow, 0, 0, 25, 25);
            using (SolidBrush core = new SolidBrush(_color))
                g.FillEllipse(core, 6, 6, 14, 14);
            using (Pen rim = new Pen(Color.FromArgb(130, Color.White), 1.2f))
                g.DrawEllipse(rim, 6.6f, 6.6f, 12.8f, 12.8f);
        }
    }

    internal sealed class GradientButton : Button
    {
        private bool _hover;
        private bool _pressed;
        public Color ColorA = Color.FromArgb(34, 211, 238);
        public Color ColorB = Color.FromArgb(56, 189, 248);
        public int CornerRadius = 14;
        public GradientButton()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw |
                     ControlStyles.SupportsTransparentBackColor, true);
            FlatStyle = FlatStyle.Flat;
            FlatAppearance.BorderSize = 0;
            BackColor = Color.Transparent;
            Font = new Font("Microsoft YaHei UI", 11f, FontStyle.Bold);
            Cursor = Cursors.Hand;
            TabStop = true;
        }
        public void SetColors(Color a, Color b, Color foreground)
        {
            ColorA = a; ColorB = b; ForeColor = foreground; Invalidate();
        }
        protected override void OnMouseEnter(EventArgs e) { _hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { _hover = false; _pressed = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { _pressed = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { _pressed = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            if (Width > 2 && Height > 2)
            {
                using (GraphicsPath regionPath = DrawingHelper.Rounded(new Rectangle(0, 0, Width, Height), CornerRadius))
                    Region = new Region(regionPath);
            }
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            // The control is clipped to its rounded Region, so the parent's gradient
            // stays visible at the corners instead of a dark rectangular halo.
            Rectangle r = new Rectangle(0, 0, Width, Height);
            using (GraphicsPath path = DrawingHelper.Rounded(r, CornerRadius))
            {
                Color a = Enabled ? ColorA : Color.FromArgb(71, 85, 105);
                Color b = Enabled ? ColorB : Color.FromArgb(100, 116, 139);
                using (LinearGradientBrush brush = new LinearGradientBrush(r, a, b, 18f))
                    g.FillPath(brush, path);
                if (_pressed && Enabled)
                    using (SolidBrush sh = new SolidBrush(Color.FromArgb(38, 0, 0, 0))) g.FillPath(sh, path);
                else if (_hover && Enabled)
                    using (SolidBrush hi = new SolidBrush(Color.FromArgb(26, 255, 255, 255))) g.FillPath(hi, path);
                if (Focused && Enabled)
                {
                    using (GraphicsPath inner = DrawingHelper.Rounded(new Rectangle(1, 1, Width - 2, Height - 2), Math.Max(1, CornerRadius - 1)))
                    using (Pen p = new Pen(Color.FromArgb(150, Color.White), 1.4f)) g.DrawPath(p, inner);
                }
            }
            Color textColor = Enabled ? ForeColor : Color.FromArgb(203, 213, 225);
            TextRenderer.DrawText(g, Text, Font, r, textColor,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter |
                TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
        }
    }

    internal sealed class RoundedPanel : Panel
    {
        public int Radius = 18;
        public Color BorderColor = Color.FromArgb(43, 79, 132);
        public RoundedPanel()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw |
                     ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.FromArgb(17, 34, 70);
            TabStop = false;
        }
        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            if (Width > Radius && Height > Radius)
                Region = new Region(DrawingHelper.Rounded(new Rectangle(0, 0, Width, Height), Radius));
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (GraphicsPath p = DrawingHelper.Rounded(r, Radius))
            {
                using (LinearGradientBrush b = new LinearGradientBrush(r,
                    Color.FromArgb(21, 41, 84), Color.FromArgb(12, 28, 61), 90f))
                    g.FillPath(b, p);
                using (Pen pen = new Pen(BorderColor, 1.3f)) g.DrawPath(pen, p);
            }
        }
    }

    internal sealed class MainForm : Form
    {
        private readonly string _scriptPath;
        private readonly Image _logo;
        private bool _enabled;
        private bool _busy;
        private bool _pendingEnable;
        private bool _waitingForChatGpt;
        private System.Windows.Forms.Timer _chatWaitTimer;
        private string _closingKind = "";
        private string _errorKind = "";
        private int _errorCode;

        private Label _title;
        private Label _subtitle;
        private Label _closeLabel;
        private RoundedPanel _card;
        private StatusDot _dot;
        private Label _status;
        private Label _question;
        private Label _detail;
        private GradientButton _primary;
        private GradientButton _secondary;
        private Label _footer;

        private static readonly Color Mint = Color.FromArgb(94, 234, 212);
        private static readonly Color Cyan = Color.FromArgb(34, 211, 238);
        private static readonly Color Amber = Color.FromArgb(251, 191, 36);
        private static readonly Color Salmon = Color.FromArgb(251, 113, 133);
        private static readonly Color Pale = Color.FromArgb(241, 245, 249);
        private static readonly Color Muted = Color.FromArgb(148, 163, 184);

        public MainForm(string scriptPath)
        {
            _scriptPath = scriptPath;
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("GptNetFix.assets.logo"))
            {
                if (s != null)
                {
                    using (Image raw = Image.FromStream(s)) _logo = new Bitmap(raw);
                }
            }
            BuildUi();
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            try
            {
                using (GraphicsPath p = DrawingHelper.Rounded(new Rectangle(0, 0, Width, Height), 28))
                    Region = new Region(p);
            }
            catch { }
        }

        private Label MakeLabel(string text, float size, FontStyle style, Color color, Point location, Size sz)
        {
            Label l = new Label();
            l.Text = text;
            l.AutoSize = false;
            l.Location = location;
            l.Size = sz;
            l.BackColor = Color.Transparent;
            l.ForeColor = color;
            l.Font = new Font("Microsoft YaHei UI", size, style, GraphicsUnit.Point);
            l.TextAlign = ContentAlignment.MiddleLeft;
            l.UseMnemonic = false;
            return l;
        }

        private void EnableDrag(Control c)
        {
            c.MouseDown += delegate(object sender, MouseEventArgs e)
            {
                if (e.Button == MouseButtons.Left)
                {
                    Native.ReleaseCapture();
                    Native.SendMessage(Handle, Native.WM_NCLBUTTONDOWN, Native.HTCAPTION, 0);
                }
            };
        }

        private void BuildUi()
        {
            Text = "GptNetFix";
            try
            {
                string exe = Application.ExecutablePath;
                Icon extracted = Icon.ExtractAssociatedIcon(exe);
                if (extracted != null) Icon = extracted;
            }
            catch { }
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(480, 336);
            ShowInTaskbar = false;
            TopMost = true;
            KeyPreview = true;
            DoubleBuffered = true;
            SetStyle(ControlStyles.OptimizedDoubleBuffer | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            BackColor = Color.FromArgb(8, 20, 48);

            _title = MakeLabel("GptNetFix", 22f, FontStyle.Bold, Color.White, new Point(110, 22), new Size(300, 36));
            _title.Font = new Font("Segoe UI", 22f, FontStyle.Bold, GraphicsUnit.Point);
            _subtitle = MakeLabel("ChatGPT 语音 · Codex · Skydive 网络修复", 9.5f, FontStyle.Regular,
                Color.FromArgb(147, 197, 253), new Point(112, 60), new Size(330, 24));
            _closeLabel = MakeLabel("×", 17f, FontStyle.Regular, Color.FromArgb(148, 163, 184),
                new Point(432, 14), new Size(30, 32));
            _closeLabel.Font = new Font("Segoe UI", 17f, FontStyle.Regular, GraphicsUnit.Point);
            _closeLabel.TextAlign = ContentAlignment.MiddleCenter;
            _closeLabel.Cursor = Cursors.Hand;
            _closeLabel.Click += delegate { if (!_busy) { StopWaitingForChatGpt(); Close(); } };
            _closeLabel.MouseEnter += delegate { _closeLabel.ForeColor = Color.White; };
            _closeLabel.MouseLeave += delegate { _closeLabel.ForeColor = Color.FromArgb(148, 163, 184); };

            _card = new RoundedPanel();
            _card.Location = new Point(24, 106);
            _card.Size = new Size(432, 122);
            _card.Radius = 18;
            _dot = new StatusDot();
            _dot.Location = new Point(20, 20);
            _status = MakeLabel("", 15f, FontStyle.Bold, Amber, new Point(58, 14), new Size(350, 32));
            _question = MakeLabel("", 10.5f, FontStyle.Bold, Pale, new Point(20, 53), new Size(392, 28));
            _detail = MakeLabel("", 8.5f, FontStyle.Regular, Muted, new Point(20, 85), new Size(392, 24));
            _card.Controls.Add(_dot);
            _card.Controls.Add(_status);
            _card.Controls.Add(_question);
            _card.Controls.Add(_detail);

            _primary = new GradientButton();
            _primary.Location = new Point(24, 248);
            _primary.Size = new Size(210, 50);
            _primary.Click += delegate { PrimaryClicked(); };
            _secondary = new GradientButton();
            _secondary.Location = new Point(246, 248);
            _secondary.Size = new Size(210, 50);
            _secondary.Text = "取消";
            _secondary.SetColors(Color.FromArgb(30, 58, 109), Color.FromArgb(22, 45, 88), Color.FromArgb(203, 213, 225));
            _secondary.Click += delegate { if (!_busy) { StopWaitingForChatGpt(); Close(); } };

            _footer = MakeLabel("无托盘  ·  无常驻  ·  关闭即停", 8.2f, FontStyle.Regular,
                Color.FromArgb(112, 134, 172), new Point(24, 306), new Size(432, 20));
            _footer.TextAlign = ContentAlignment.MiddleCenter;

            Controls.Add(_title);
            Controls.Add(_subtitle);
            Controls.Add(_closeLabel);
            Controls.Add(_card);
            Controls.Add(_primary);
            Controls.Add(_secondary);
            Controls.Add(_footer);

            EnableDrag(this);
            EnableDrag(_title);
            EnableDrag(_subtitle);
            EnableDrag(_footer);

            Shown += delegate
            {
                Native.SetForegroundWindow(Handle);
                _enabled = IsEnabled();
                if (!_enabled && !IsChatGptRunning())
                {
                    StartWaitingForChatGpt();
                    _secondary.Focus();
                }
                else
                {
                    UpdateUi();
                    _primary.Focus();
                }
            };
            FormClosed += delegate { StopWaitingForChatGpt(); };
            KeyDown += delegate(object sender, KeyEventArgs e)
            {
                if (e.KeyCode == Keys.Escape && !_busy) { StopWaitingForChatGpt(); Close(); }
            };
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            using (LinearGradientBrush bg = new LinearGradientBrush(ClientRectangle,
                Color.FromArgb(6, 15, 39), Color.FromArgb(8, 52, 88), 18f))
                g.FillRectangle(bg, ClientRectangle);
            // subtle cyan glow behind the logo
            using (GraphicsPath gp = new GraphicsPath())
            {
                gp.AddEllipse(-30, -50, 250, 210);
                using (PathGradientBrush pgb = new PathGradientBrush(gp))
                {
                    pgb.CenterColor = Color.FromArgb(42, 34, 211, 238);
                    pgb.SurroundColors = new Color[] { Color.FromArgb(0, 34, 211, 238) };
                    g.FillPath(pgb, gp);
                }
            }
            if (_logo != null)
            {
                g.DrawImage(_logo, new Rectangle(24, 22, 72, 72));
            }
            Rectangle border = new Rectangle(1, 1, Width - 3, Height - 3);
            using (GraphicsPath p = DrawingHelper.Rounded(border, 27))
            using (Pen pen = new Pen(Color.FromArgb(88, 91, 155, 235), 1.4f))
                g.DrawPath(pen, p);
        }

        private void PrimaryClicked()
        {
            if (_busy) return;
            StartAction(!_enabled);
        }

        private static bool IsChatGptRunning()
        {
            Process[] processes = null;
            try
            {
                processes = Process.GetProcessesByName("ChatGPT");
                foreach (Process p in processes)
                {
                    try
                    {
                        if (!p.HasExited && p.MainWindowHandle != IntPtr.Zero) return true;
                    }
                    catch { }
                }
            }
            catch { }
            finally
            {
                if (processes != null)
                    foreach (Process p in processes) { try { p.Dispose(); } catch { } }
            }
            return false;
        }

        private void StartWaitingForChatGpt()
        {
            _waitingForChatGpt = true;
            _errorKind = "";
            if (_chatWaitTimer == null)
            {
                _chatWaitTimer = new System.Windows.Forms.Timer();
                _chatWaitTimer.Interval = 800;
                _chatWaitTimer.Tick += delegate
                {
                    if (!_waitingForChatGpt || !IsChatGptRunning()) return;
                    _chatWaitTimer.Stop();
                    _waitingForChatGpt = false;
                    StartAction(true);
                };
            }
            UpdateUi();
            _chatWaitTimer.Start();
        }

        private void StopWaitingForChatGpt()
        {
            _waitingForChatGpt = false;
            if (_chatWaitTimer != null) _chatWaitTimer.Stop();
        }

        private void StartAction(bool enable)
        {
            _busy = true;
            _pendingEnable = enable;
            _closingKind = "";
            _errorKind = "";
            UpdateUi();
            BackgroundWorker worker = new BackgroundWorker();
            worker.DoWork += delegate(object s, DoWorkEventArgs ev)
            {
                ev.Result = RunScript(enable ? "Enable" : "Disable");
            };
            worker.RunWorkerCompleted += delegate(object s, RunWorkerCompletedEventArgs ev)
            {
                int code = 99;
                if (ev.Error == null && ev.Result is int) code = (int)ev.Result;
                _busy = false;
                _enabled = IsEnabled();
                if (code == 0)
                {
                    _enabled = enable;
                    _closingKind = enable ? "enabled" : "disabled";
                    UpdateUi();
                    System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
                    timer.Interval = 950;
                    timer.Tick += delegate { timer.Stop(); Close(); };
                    timer.Start();
                }
                else
                {
                    _errorKind = enable ? "enable" : "disable";
                    _errorCode = code;
                    UpdateUi();
                }
                worker.Dispose();
            };
            worker.RunWorkerAsync();
        }

        private int RunScript(string action)
        {
            try
            {
                string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),
                    "System32\\WindowsPowerShell\\v1.0\\powershell.exe");
                if (!File.Exists(ps)) ps = "powershell.exe";
                ProcessStartInfo psi = new ProcessStartInfo();
                psi.FileName = ps;
                psi.Arguments = "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" +
                    _scriptPath + "\" -Action " + action;
                psi.WorkingDirectory = Path.GetDirectoryName(_scriptPath);
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.WindowStyle = ProcessWindowStyle.Hidden;
                using (Process p = Process.Start(psi))
                {
                    if (p == null) return 99;
                    if (!p.WaitForExit(45000))
                    {
                        try { p.Kill(); } catch { }
                        return 98;
                    }
                    return p.ExitCode;
                }
            }
            catch { return 99; }
        }

        private static bool IsEnabled()
        {
            try
            {
                string stateFile = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "GptNetFix", "tun.state");
                return File.Exists(stateFile);
            }
            catch { }
            return false;
        }

        private void UpdateUi()
        {
            _primary.Enabled = true;
            _secondary.Enabled = true;
            _footer.Text = "无托盘  ·  无常驻  ·  关闭即停";
            if (_busy)
            {
                bool en = _pendingEnable;
                _dot.DotColor = Cyan;
                _status.ForeColor = Cyan;
                _status.Text = en ? "正在启用…" : "正在关闭…";
                _question.ForeColor = Pale;
                _question.Text = en ? "正在切换规则模式并启动隐藏转发引擎，请稍候" : "正在恢复网络设置并清理，请稍候";
                _detail.ForeColor = Muted;
                _detail.Text = "请勿重复点击，也请不要关闭本窗口";
                _primary.SetColors(Color.FromArgb(56, 189, 248), Color.FromArgb(34, 211, 238), Color.FromArgb(6, 20, 40));
                _primary.Text = en ? "正在启用…" : "正在关闭…";
                _primary.Enabled = false;
            }
            else if (_closingKind == "enabled")
            {
                _dot.DotColor = Mint;
                _status.ForeColor = Mint;
                _status.Text = "已启用";
                _question.ForeColor = Pale;
                _question.Text = "修复完成，窗口即将自动关闭";
                _detail.ForeColor = Muted;
                _detail.Text = "再次双击图标即可查看状态或关闭 GptNetFix";
                _primary.SetColors(Color.FromArgb(255, 170, 110), Color.FromArgb(255, 138, 92), Color.FromArgb(34, 16, 6));
                _primary.Text = "已启用 GptNetFix";
                _primary.Enabled = false;
            }
            else if (_closingKind == "disabled")
            {
                _dot.DotColor = Color.FromArgb(147, 197, 253);
                _status.ForeColor = Color.FromArgb(147, 197, 253);
                _status.Text = "已关闭";
                _question.ForeColor = Pale;
                _question.Text = "GptNetFix 已关闭，窗口即将自动关闭";
                _detail.ForeColor = Muted;
                _detail.Text = "GptNetFix 已停止，后台无任何残留";
                _primary.SetColors(Color.FromArgb(34, 211, 238), Color.FromArgb(56, 189, 248), Color.FromArgb(6, 20, 40));
                _primary.Text = "GptNetFix 已关闭";
                _primary.Enabled = false;
            }
            else if (_errorKind != "")
            {
                _dot.DotColor = Salmon;
                _status.ForeColor = Salmon;
                _status.Text = _errorKind == "enable" ? "启用失败" : "关闭失败";
                _question.ForeColor = Pale;
                _question.Text = ErrorText(_errorKind, _errorCode);
                _detail.ForeColor = Color.FromArgb(253, 164, 175);
                _detail.Text = "详情见 %LOCALAPPDATA%\\GptNetFix\\gptnetfix.log";
                _primary.SetColors(Color.FromArgb(34, 211, 238), Color.FromArgb(56, 189, 248), Color.FromArgb(6, 20, 40));
                _primary.Text = _errorKind == "enable" ? "重试启用" : "重试关闭";
            }
            else if (_waitingForChatGpt)
            {
                _dot.DotColor = Amber;
                _status.ForeColor = Amber;
                _status.Text = "检测不到 GPT";
                _question.ForeColor = Pale;
                _question.Text = "请先打开 ChatGPT";
                _detail.ForeColor = Muted;
                _detail.Text = "检测到后自动启用转发引擎，然后窗口自动隐藏";
                _primary.SetColors(Color.FromArgb(71, 85, 105), Color.FromArgb(51, 65, 85), Color.FromArgb(203, 213, 225));
                _primary.Text = "等待 ChatGPT 启动…";
                _primary.Enabled = false;
                _secondary.Text = "取消";
                _footer.Text = "无托盘  ·  等待期间保留窗口  ·  启用后自动隐藏";
            }
            else if (_enabled)
            {
                _dot.DotColor = Mint;
                _status.ForeColor = Mint;
                _status.Text = "已启用";
                _question.ForeColor = Pale;
                _question.Text = "GptNetFix 正在运行，是否关闭？";
                _detail.ForeColor = Muted;
                _detail.Text = "不改系统代理 · ChatGPT 已按进程接管 · 其他软件继续走 Clash Verge";
                _primary.SetColors(Color.FromArgb(255, 165, 110), Color.FromArgb(255, 122, 89), Color.FromArgb(38, 16, 8));
                _primary.Text = "关闭 GptNetFix";
            }
            else
            {
                _dot.DotColor = Amber;
                _status.ForeColor = Amber;
                _status.Text = "当前未启用";
                _question.ForeColor = Pale;
                _question.Text = "是否启用 GptNetFix？";
                _detail.ForeColor = Muted;
                _detail.Text = "不改系统代理和 Clash · 只接管 ChatGPT/Codex/Skydive";
                _primary.SetColors(Color.FromArgb(34, 211, 238), Color.FromArgb(56, 189, 248), Color.FromArgb(6, 20, 40));
                _primary.Text = "启用 GptNetFix";
            }
            Invalidate();
        }

        private static string ErrorText(string kind, int code)
        {
            if (kind == "disable") return "关闭时遇到问题，请重试或重启电脑。";
            switch (code)
            {
                case 3: return "Clash Verge 没有运行，请先启动并连接。";
                case 4: return "Clash 未就绪，请确认订阅节点已连接。";
                case 5: return "请先在 Clash Verge 中开启规则模式并关闭 TUN；GptNetFix 不会改这些全局设置。";
                case 6: return "本地转发引擎启动失败，请查看日志后重试。";
                default: return "操作失败，请重试或查看日志。";
            }
        }
    }

    internal static class Program
    {
        [STAThread]
        private static void Main()
        {
            bool created;
            using (Mutex mutex = new Mutex(true, "Local\\GptNetFix.SingleInstance", out created))
            {
                if (!created) return;
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                string exeDir = AppDomain.CurrentDomain.BaseDirectory;
                string engine = Path.Combine(Path.Combine(exeDir, "engine"), "GptNetFix.ps1");
                try
                {
                    if (!File.Exists(engine)) throw new Exception("engine script missing");
                    Application.Run(new MainForm(engine));
                }
                catch (Exception ex)
                {
                    MessageBox.Show("GptNetFix 启动失败：" + ex.Message, "GptNetFix",
                        MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
            }
        }
    }
}
