// Hold Space in Codex CLI to dictate: holds F20, the push-to-talk key of Handy, which then pastes the
// text into the composer. Nothing is submitted.
//
// Codex has the keyboard when the window in front is
//   - a terminal whose title has the part "codex" (the "app-name" item of tui.terminal_title), or
//   - the Herdr app, and its codex-hold-to-talk mod says so in active.txt.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

enum Act { None, Start, Stop }

// Decides only; sends nothing. Times are in milliseconds.
class HoldRule {
  public const int HoldMs = 350;
  bool down, armed, recording;
  long since;

  // True: swallow this key press.
  public bool SpaceDown(long now, bool active, bool modifiers) {
    if (down) return armed;            // auto-repeat of a held Space
    down = true; since = now;
    armed = active && !modifiers;
    return false;                      // the first press always types, so normal typing has no delay
  }
  public void OtherDown() { if (!recording) armed = false; }
  public Act Tick(long now, bool active) {
    if (!down || !armed || recording || now - since < HoldMs) return Act.None;
    if (!active) { armed = false; return Act.None; }
    recording = true;
    return Act.Start;
  }
  public Act SpaceUp() {
    bool was = recording;
    down = armed = recording = false;
    return was ? Act.Stop : Act.None;
  }
}

static class HoldToTalk {
  const ushort TalkKey = 0x83;        // F20: no keyboard has it, so nothing else reacts
  const int StaleMs = 15000;           // the mod refreshes active.txt every 4 s
  static readonly IntPtr Mark = new IntPtr(0x564F4943);
  static readonly HoldRule rule = new HoldRule();
  static readonly Stopwatch clock = Stopwatch.StartNew();
  static volatile bool active;
  static volatile bool stop;
  static readonly string herdrState = Path.Combine(
    Environment.GetEnvironmentVariable("HERDR_APP_HOME")
      ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), @".config\herdr-app"),
    @"codex-hold-to-talk\active.txt");
  static readonly HashSet<string> terminals = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
    "WindowsTerminal", "WindowsTerminalPreview", "wezterm-gui", "alacritty",
  };
  static HookProc proc = OnKey;        // kept alive for Windows
  static IntPtr hook;
  static bool talking;

  [STAThread]
  static int Main(string[] args) {
    if (args.Length == 1 && args[0] == "--test") return Test();
    bool first;
    using (var one = new Mutex(true, "CodexHoldToTalk", out first)) {
      if (!first) return 0;
      StartHandy();
      var watch = new Thread(Watch) { IsBackground = true };
      watch.Start();
      hook = SetWindowsHookEx(13, proc, GetModuleHandle(null), 0);
      if (hook == IntPtr.Zero) return 1;
      var timer = new System.Windows.Forms.Timer { Interval = 25 };
      timer.Tick += delegate { OnTick(); };
      timer.Start();
      Application.Run();
      UnhookWindowsHookEx(hook);
    }
    return 0;
  }

  static void Watch() {
    while (true) {
      active = CodexInFront();
      Thread.Sleep(60);
    }
  }

  static bool CodexInFront() {
    var window = GetForegroundWindow();
    uint pid;
    GetWindowThreadProcessId(window, out pid);
    string program;
    try { using (var p = Process.GetProcessById((int)pid)) program = p.ProcessName; }
    catch (ArgumentException) { return false; }        // it closed meanwhile
    catch (InvalidOperationException) { return false; }
    if (program == "herdr-app") return HerdrSaysCodex();
    if (!terminals.Contains(program)) return false;
    var title = new StringBuilder(1024);
    GetWindowText(window, title, title.Capacity);
    return IsCodexTitle(title.ToString());
  }

  // Codex joins the items of its title with " | " and may put a spinner before the first one.
  static bool IsCodexTitle(string title) {
    foreach (var part in title.Split(new[] { " | " }, StringSplitOptions.None)) {
      int start = 0;
      while (start < part.Length && !char.IsLetterOrDigit(part[start])) start++;
      if (part.Substring(start).Trim() == "codex") return true;
    }
    return false;
  }

  static bool HerdrSaysCodex() {
    try {
      if ((DateTime.UtcNow - File.GetLastWriteTimeUtc(herdrState)).TotalMilliseconds > StaleMs) return false;
      return File.ReadAllText(herdrState).Trim() == "1";
    } catch (IOException) { return active; }            // the mod is writing it right now
    catch (UnauthorizedAccessException) { return active; }
  }

  static IntPtr OnKey(int code, IntPtr message, ref KeyInfo key) {
    if (code < 0 || key.extra == Mark) return CallNextHookEx(hook, code, message, ref key);
    int m = message.ToInt32();
    bool isDown = m == 0x100 || m == 0x104;
    if (key.vk != 0x20) { if (isDown) rule.OtherDown(); }
    else if (isDown) { if (rule.SpaceDown(clock.ElapsedMilliseconds, active, Modifiers())) return new IntPtr(1); }
    else if (rule.SpaceUp() == Act.Stop) stop = true;
    return CallNextHookEx(hook, code, message, ref key);
  }

  static bool Modifiers() {
    foreach (int vk in new[] { 0x10, 0x11, 0x12, 0x5B, 0x5C })
      if ((GetAsyncKeyState(vk) & 0x8000) != 0) return true;
    return false;
  }

  static void OnTick() {
    if (!talking && rule.Tick(clock.ElapsedMilliseconds, active) == Act.Start) {
      talking = true;
      Send(Key(0x08, 0), Key(0x08, 2)); // remove the space typed by the first press
      Send(Key(TalkKey, 0));
    }
    if (stop) {
      stop = talking = false;
      Send(Key(TalkKey, 2));
    }
  }

  static void StartHandy() {
    if (Process.GetProcessesByName("handy").Length > 0) return;
    string exe = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Handy\handy.exe");
    if (File.Exists(exe)) Process.Start(new ProcessStartInfo(exe, "--start-hidden") { UseShellExecute = true });
  }

  static void Send(params Input[] inputs) {
    SendInput((uint)inputs.Length, inputs, Marshal.SizeOf(typeof(Input)));
  }
  static Input Key(ushort vk, uint flags) { return new Input { type = 1, vk = vk, flags = flags, extra = Mark }; }

  static int Test() {
    int bad = 0;
    Action<string, bool> check = (name, ok) => { Console.WriteLine((ok ? "ok   " : "FAIL ") + name); if (!ok) bad++; };
    var r = new HoldRule();
    check("tap types a space", !r.SpaceDown(0, true, false) && r.Tick(100, true) == Act.None && r.SpaceUp() == Act.None);
    r = new HoldRule(); r.SpaceDown(0, true, false);
    check("repeats are swallowed", r.SpaceDown(250, true, false));
    check("hold starts once", r.Tick(350, true) == Act.Start && r.Tick(400, true) == Act.None);
    r.OtherDown();
    check("release stops", r.SpaceUp() == Act.Stop && r.SpaceUp() == Act.None);
    check("next tap is normal", !r.SpaceDown(900, true, false) && r.SpaceUp() == Act.None);
    r = new HoldRule(); r.SpaceDown(0, true, false); r.OtherDown();
    check("fast typing over a space never starts", r.Tick(900, true) == Act.None && r.SpaceUp() == Act.None);
    r = new HoldRule(); r.SpaceDown(0, false, false);
    check("outside Codex repeats pass and nothing starts", !r.SpaceDown(250, false, false) && r.Tick(900, false) == Act.None);
    r = new HoldRule(); r.SpaceDown(0, true, true);
    check("Win+Space and Ctrl+Space are left alone", !r.SpaceDown(250, true, true) && r.Tick(900, true) == Act.None);
    r = new HoldRule(); r.SpaceDown(0, true, false);
    check("leaving Codex before the threshold cancels", r.Tick(400, false) == Act.None && r.Tick(500, true) == Act.None);
    check("Codex titles are recognised", IsCodexTitle("fix login | my-app | codex") && IsCodexTitle("\u280b codex")
      && IsCodexTitle("[ ! ] Action Required | my-app | codex"));
    check("other titles are not", !IsCodexTitle("codex-notes") && !IsCodexTitle(@"C:\work\codex") && !IsCodexTitle("PowerShell") && !IsCodexTitle(""));
    check("INPUT has the 64-bit size", Marshal.SizeOf(typeof(Input)) == 40);
    return bad;
  }

  [StructLayout(LayoutKind.Sequential)] struct KeyInfo { public uint vk, scan, flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit, Size = 40)] struct Input {
    [FieldOffset(0)] public uint type; [FieldOffset(8)] public ushort vk; [FieldOffset(10)] public ushort scan;
    [FieldOffset(12)] public uint flags; [FieldOffset(16)] public uint time; [FieldOffset(24)] public IntPtr extra;
  }
  delegate IntPtr HookProc(int code, IntPtr message, ref KeyInfo key);
  [DllImport("user32.dll")] static extern IntPtr SetWindowsHookEx(int id, HookProc p, IntPtr module, uint thread);
  [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr h, int code, IntPtr message, ref KeyInfo key);
  [DllImport("user32.dll")] static extern short GetAsyncKeyState(int vk);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr w, StringBuilder text, int max);
  [DllImport("user32.dll")] static extern uint SendInput(uint count, Input[] inputs, int size);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string name);
}
