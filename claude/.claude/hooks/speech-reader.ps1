# Resident reader: speaks Claude's replies, highlights the current word in a small
# floating window, and handles global hotkeys instantly. Started by speak-response.ps1.
#   Ctrl+Alt+S stop/resume   Ctrl+Alt+R restart   Ctrl+Alt+B back a sentence
#   Ctrl+Alt+N skip sentence Ctrl+Alt+H show/hide the window
#   Ctrl+Alt+Up faster  Ctrl+Alt+Down slower (saved to speak.config.json)   (tray icon > Exit to quit)

$dir = Join-Path $env:USERPROFILE ".claude\hooks"
$created = $false
$mutex = New-Object Threading.Mutex($true, "Local\ClaudeSpeechReader", [ref]$created)
if (-not $created) { exit 0 }

Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing, System.Speech -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Speech.Synthesis;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Forms;

public class ReaderForm : Form
{
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);

    string dir, textFile, cmdFile, cfgFile;
    RichTextBox rtb;
    SpeechSynthesizer synth = new SpeechSynthesizer();
    List<string> sents = new List<string>();
    List<int> starts = new List<int>();
    int idx = 0, hlStart = -1, hlLen = 0;
    bool speaking = false, allowShow = false, exiting = false, showWindow = true;
    Timer timer = new Timer();
    NotifyIcon tray = new NotifyIcon();
    Color back = Color.FromArgb(30, 30, 34), fore = Color.FromArgb(225, 225, 230);

    public ReaderForm(string d)
    {
        dir = d;
        textFile = Path.Combine(d, ".speak.txt");
        cmdFile = Path.Combine(d, ".speak.cmd");
        cfgFile = Path.Combine(d, "speak.config.json");

        Text = "Claude reader";
        FormBorderStyle = FormBorderStyle.SizableToolWindow;
        ShowInTaskbar = false;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        Size = new Size(560, 280);
        var wa = Screen.PrimaryScreen.WorkingArea;
        Location = new Point(wa.Right - Width - 16, wa.Bottom - Height - 16);
        BackColor = back;

        rtb = new RichTextBox();
        rtb.Dock = DockStyle.Fill;
        rtb.ReadOnly = true;
        rtb.BorderStyle = BorderStyle.None;
        rtb.BackColor = back;
        rtb.ForeColor = fore;
        rtb.Font = new Font("Segoe UI", 15f);
        rtb.TabStop = false;
        Controls.Add(rtb);

        var menu = new ContextMenuStrip();
        menu.Items.Add("Show / hide", null, delegate { ToggleWindow(); });
        menu.Items.Add("Exit", null, delegate { exiting = true; Application.Exit(); });
        tray.Icon = SystemIcons.Information;
        tray.Text = "Claude reader";
        tray.ContextMenuStrip = menu;
        tray.Visible = true;

        synth.SpeakProgress += delegate(object s, SpeakProgressEventArgs e)
        {
            int pos = e.CharacterPosition, len = e.CharacterCount;
            BeginInvoke((Action)delegate { if (speaking) Highlight(pos, len); });
        };
        synth.SpeakCompleted += delegate(object s, SpeakCompletedEventArgs e)
        {
            if (e.Cancelled) return;
            BeginInvoke((Action)delegate { if (speaking) { idx++; SpeakCurrent(); } });
        };

        timer.Interval = 150;
        timer.Tick += delegate { CheckCommand(); };
        timer.Start();

        var h = Handle; // force handle creation so hotkeys register while hidden
    }

    protected override CreateParams CreateParams
    {
        get { var cp = base.CreateParams; cp.ExStyle |= 0x08000000 | 0x80; return cp; } // no-activate, tool window
    }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override void SetVisibleCore(bool v) { base.SetVisibleCore(allowShow ? v : false); }

    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        uint m = 0x0002 | 0x0001; // ctrl + alt
        RegisterHotKey(Handle, 1, m, (uint)Keys.S);
        RegisterHotKey(Handle, 2, m, (uint)Keys.R);
        RegisterHotKey(Handle, 3, m, (uint)Keys.B);
        RegisterHotKey(Handle, 4, m, (uint)Keys.N);
        RegisterHotKey(Handle, 5, m, (uint)Keys.H);
        RegisterHotKey(Handle, 6, m, (uint)Keys.Up);
        RegisterHotKey(Handle, 7, m, (uint)Keys.Down);
        RegisterHotKey(Handle, 8, m, (uint)Keys.T);
    }

    protected override void OnFormClosing(FormClosingEventArgs e)
    {
        if (!exiting) { e.Cancel = true; Hide(); return; }
        for (int i = 1; i <= 8; i++) UnregisterHotKey(Handle, i);
        tray.Visible = false;
        base.OnFormClosing(e);
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0x0312)
        {
            switch (m.WParam.ToInt32())
            {
                case 1: if (speaking) { speaking = false; synth.SpeakAsyncCancelAll(); } else { if (idx >= sents.Count) idx = 0; SpeakCurrent(); } break;
                case 2: idx = 0; SpeakCurrent(); break;
                case 3: idx = Math.Max(0, idx - 1); SpeakCurrent(); break;
                case 4: idx = Math.Min(sents.Count, idx + 1); SpeakCurrent(); break;
                case 5: ToggleWindow(); break;
                case 6: ChangeRate(1); break;
                case 7: ChangeRate(-1); break;
                case 8: ReadSelection(); break;
            }
        }
        base.WndProc(ref m);
    }

    void ChangeRate(int delta)
    {
        string cfg = File.Exists(cfgFile) ? File.ReadAllText(cfgFile) : "";
        var r = Regex.Match(cfg, "\"rate\"\\s*:\\s*(-?\\d+)");
        int rate = r.Success ? int.Parse(r.Groups[1].Value) : 0;
        rate = Math.Max(-10, Math.Min(10, rate + delta));
        string entry = "\"rate\": " + rate;
        if (r.Success) cfg = cfg.Remove(r.Index, r.Length).Insert(r.Index, entry);
        else if (cfg.Contains("{")) cfg = cfg.Insert(cfg.IndexOf("{") + 1, entry + ", ").Replace(", }", " }");
        else cfg = "{" + entry + "}";
        File.WriteAllText(cfgFile, cfg);
        Text = "Claude reader - speed " + rate;
        if (speaking) SpeakCurrent();
    }

    void ToggleWindow()
    {
        if (Visible) { Hide(); } else { allowShow = true; Show(); }
    }

    void CheckCommand()
    {
        if (!File.Exists(cmdFile)) return;
        string cmd = "";
        try { cmd = File.ReadAllText(cmdFile).Trim(); File.Delete(cmdFile); } catch { return; }
        if (cmd == "new") { LoadText(); idx = 0; SpeakCurrent(); }
    }

    // Ctrl+Alt+T: read whatever text is selected in any app (e.g. a browser tab)
    void ReadSelection()
    {
        string old = null;
        try { if (Clipboard.ContainsText()) old = Clipboard.GetText(); Clipboard.Clear(); } catch { }
        keybd_event(0x12, 0, 2, UIntPtr.Zero); keybd_event(0x11, 0, 2, UIntPtr.Zero); // release held Alt, Ctrl
        keybd_event(0x11, 0, 0, UIntPtr.Zero); keybd_event(0x43, 0, 0, UIntPtr.Zero);
        keybd_event(0x43, 0, 2, UIntPtr.Zero); keybd_event(0x11, 0, 2, UIntPtr.Zero);
        var t = new Timer();
        t.Interval = 300;
        t.Tick += delegate
        {
            t.Stop(); t.Dispose();
            string sel = "";
            try { if (Clipboard.ContainsText()) sel = Clipboard.GetText(); if (old != null) Clipboard.SetText(old); } catch { }
            sel = Regex.Replace(sel.Trim(), @"\s*\r?\n\s*", ". ");
            sel = Regex.Replace(sel, @"\.(\s*\.)+", ".");
            if (sel.Length == 0) return;
            if (sel.Length > 8000) sel = sel.Substring(0, 8000);
            LoadString(sel); idx = 0; SpeakCurrent();
        };
        t.Start();
    }

    void LoadText() { LoadString(File.ReadAllText(textFile, Encoding.UTF8)); }

    void LoadString(string text)
    {
        sents.Clear(); starts.Clear();
        var sb = new StringBuilder();
        foreach (var s in Regex.Split(text, @"(?<=[.!?])\s+"))
        {
            if (s.Trim().Length == 0) continue;
            starts.Add(sb.Length);
            sents.Add(s);
            sb.Append(s).Append(' ');
        }
        rtb.Text = sb.ToString();
        hlStart = -1; hlLen = 0;
        string cfg = File.Exists(cfgFile) ? File.ReadAllText(cfgFile) : "";
        var w = Regex.Match(cfg, "\"window\"\\s*:\\s*(true|false)");
        showWindow = !(w.Success && w.Groups[1].Value == "false");
        if (showWindow && !Visible) { allowShow = true; Show(); }
    }

    void ApplyConfig()
    {
        string cfg = File.Exists(cfgFile) ? File.ReadAllText(cfgFile) : "";
        var r = Regex.Match(cfg, "\"rate\"\\s*:\\s*(-?\\d+)");
        synth.Rate = r.Success ? Math.Max(-10, Math.Min(10, int.Parse(r.Groups[1].Value))) : 0;
        var v = Regex.Match(cfg, "\"voice\"\\s*:\\s*\"([^\"]+)\"");
        if (v.Success) { try { synth.SelectVoice(v.Groups[1].Value); } catch { } }
    }

    void SpeakCurrent()
    {
        synth.SpeakAsyncCancelAll();
        if (idx >= sents.Count) { speaking = false; ClearHighlight(); return; }
        ApplyConfig();
        speaking = true;
        synth.SpeakAsync(Pronounce(sents[idx]));
    }

    // Applies same-length respellings from speak.pronunciations.txt so highlight positions stay aligned
    string Pronounce(string s)
    {
        string file = Path.Combine(dir, "speak.pronunciations.txt");
        if (!File.Exists(file)) return s;
        foreach (var line in File.ReadAllLines(file))
        {
            if (line.Trim().Length == 0 || line.TrimStart().StartsWith("#")) continue;
            int i = line.IndexOf(" => ");
            if (i < 0) continue;
            string pattern = line.Substring(0, i), repl = line.Substring(i + 4);
            try
            {
                s = Regex.Replace(s, pattern, delegate(Match m)
                {
                    string r = m.Result(repl);
                    return r.Length == m.Length ? r : m.Value;
                });
            }
            catch { }
        }
        return s;
    }

    void ClearHighlight()
    {
        if (hlStart < 0) return;
        rtb.Select(hlStart, hlLen);
        rtb.SelectionBackColor = back;
        rtb.SelectionColor = fore;
        hlStart = -1;
    }

    void Highlight(int posInSentence, int len)
    {
        if (idx >= starts.Count) return;
        SendMessage(rtb.Handle, 0x000B, IntPtr.Zero, IntPtr.Zero); // stop redraw while formatting
        ClearHighlight();
        hlStart = starts[idx] + posInSentence;
        hlLen = len;
        rtb.Select(hlStart, hlLen);
        rtb.SelectionBackColor = Color.Gold;
        rtb.SelectionColor = Color.Black;
        rtb.Select(hlStart, 0);
        SendMessage(rtb.Handle, 0x000B, (IntPtr)1, IntPtr.Zero);
        rtb.Invalidate();

        // Scroll only when the word nears the bottom edge or leaves the top, never per word
        int y = rtb.GetPositionFromCharIndex(hlStart).Y;
        int lineH = rtb.Font.Height;
        if (y < 0 || y > rtb.ClientSize.Height - lineH * 2)
        {
            int target = lineH; // put the word on the second line from the top
            int lines = (y - target) / lineH;
            SendMessage(rtb.Handle, 0x00B6, IntPtr.Zero, (IntPtr)lines);
        }
    }
}
'@

[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run((New-Object ReaderForm $dir))
$mutex.ReleaseMutex()
