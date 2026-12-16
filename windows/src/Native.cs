using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;

namespace Tock
{
    static class Native
    {
        [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
        [StructLayout(LayoutKind.Sequential)]
        public struct RECT
        {
            public int L, T, R, B;
            public int W => R - L;
            public int H => B - T;
            public bool Has(POINT p) => p.X >= L && p.X < R && p.Y >= T && p.Y < B;
        }
        [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
        [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
        [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
        [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
        [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);
        [DllImport("user32.dll")] public static extern bool SetWindowDisplayAffinity(IntPtr h, uint a);
        [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
        [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
        [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, IntPtr pid);
        [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool on);
        [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();

        /// 윈도우가 앞으로 나오는 것을 막으면, 지금 앞에 있는 창과 입력을 잠깐 이어서 다시 시도
        public static void TakeForeground(IntPtr h)
        {
            if (SetForegroundWindow(h) && GetForegroundWindow() == h) return;
            uint me = GetCurrentThreadId(), other = GetWindowThreadProcessId(GetForegroundWindow(), IntPtr.Zero);
            if (other == 0 || other == me || !AttachThreadInput(me, other, true)) return;
            try { SetForegroundWindow(h); } finally { AttachThreadInput(me, other, false); }
        }
        [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
        [DllImport("user32.dll")] static extern IntPtr GetKeyboardLayout(uint thread);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int ToUnicodeEx(uint vk, uint scan, byte[] state, StringBuilder buf, int size, uint flags, IntPtr layout);
        [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);

        /// 지금 자판에서 AltGr+키가 글자를 내는지 (독일어 자판의 AltGr+E = € 같은 것)
        public static bool AltGrTypes(char k)
        {
            var st = new byte[256];
            foreach (var m in new[] { 0x11, 0x12, 0xA2, 0xA5 }) st[m] = 0x80;
            var b = new StringBuilder(8);
            var n = ToUnicodeEx(k, MapVirtualKey(k, 0), st, b, 8, 4, GetKeyboardLayout(0));   // 4: 자판 상태를 바꾸지 않음
            return n < 0 || n > 0 && b.Length > 0 && !char.IsControl(b[0]);
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct NOTIFYICONDATA
        {
            public int cbSize; public IntPtr hWnd; public int uID, uFlags, uCallbackMessage; public IntPtr hIcon;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string szTip;
            public int dwState, dwStateMask;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string szInfo;
            public int uTimeoutOrVersion;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string szInfoTitle;
            public int dwInfoFlags; public Guid guidItem; public IntPtr hBalloonIcon;
        }
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern bool Shell_NotifyIcon(int msg, ref NOTIFYICONDATA d);

        /// 트레이 알림. NotifyIcon 에는 시스템 알림음을 끄는 방법이 없어 (타이머 소리와 겹침) 같은 아이콘에 직접 보낸다. 빈 글자면 알림을 치움
        public static void Balloon(System.Windows.Forms.NotifyIcon icon, string title, string text)
        {
            const System.Reflection.BindingFlags F = System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance;
            var t = typeof(System.Windows.Forms.NotifyIcon);
            var w = t.GetField("window", F)?.GetValue(icon) as System.Windows.Forms.NativeWindow;
            if (w == null || !(t.GetField("id", F)?.GetValue(icon) is int id)) { if (text != "") icon.ShowBalloonTip(5000, title, text, System.Windows.Forms.ToolTipIcon.None); return; }
            var d = new NOTIFYICONDATA { hWnd = w.Handle, uID = id, uFlags = 0x10, szInfoTitle = title, szInfo = text, dwInfoFlags = 0x10 };   // NIF_INFO, NIIF_NOSOUND
            d.cbSize = Marshal.SizeOf(d);
            Shell_NotifyIcon(1, ref d);
        }
        [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);

        public const uint NoSize = 1, NoMove = 2, NoZ = 4, NoActivate = 16;
        static readonly IntPtr TopMost = new IntPtr(-1);

        public static IntPtr Handle(this Window w) => new WindowInteropHelper(w).EnsureHandle();
        public static double Dpi(this Window w) => VisualTreeHelper.GetDpi(w).DpiScaleX;
        public static POINT Cursor() { GetCursorPos(out var p); return p; }
        public static RECT Frame(this Window w) { GetWindowRect(w.Handle(), out var r); return r; }
        public static void MoveTo(this Window w, int x, int y) => SetWindowPos(w.Handle(), IntPtr.Zero, x, y, 0, 0, NoSize | NoZ | NoActivate);
        public static void SetFrame(this Window w, int x, int y, int ww, int hh) => SetWindowPos(w.Handle(), IntPtr.Zero, x, y, ww, hh, NoZ | NoActivate);
        public static void RaiseTopmost(this Window w) => SetWindowPos(w.Handle(), TopMost, 0, 0, 0, 0, NoSize | NoMove | NoActivate);

        /// 포커스를 뺏지 않고 Alt+Tab 에도 안 나오는 창. clickThrough 면 클릭이 뒤 창으로 통과, keyboard 면 글을 쓸 수 있음
        public static void MakeFloating(this Window w, bool clickThrough, bool keyboard = false)
        {
            const int Ex = -20, Tool = 0x80, NoAct = 0x08000000, Trans = 0x20;
            var v = GetWindowLong(w.Handle(), Ex) | Tool;
            v = keyboard ? v & ~NoAct : v | NoAct;
            SetWindowLong(w.Handle(), Ex, clickThrough ? v | Trans : v & ~Trans);
        }
        /// 화면 공유·녹화·캡처에서 제외 (Windows 10 2004 이상)
        public static bool ExcludeFromCapture(this Window w, bool on) => SetWindowDisplayAffinity(w.Handle(), on ? 0x11u : 0u);

        public static RECT WorkArea(IntPtr h)
        {
            var a = System.Windows.Forms.Screen.FromHandle(h).WorkingArea;
            return new RECT { L = a.Left, T = a.Top, R = a.Right, B = a.Bottom };
        }
        public static bool Down(int vk) => GetAsyncKeyState(vk) < 0;

        // ---- 화면 어디서든 마우스를 누르면 알려 줌 (캡슐이 열려 있는 동안만 켬) ----
        delegate IntPtr HookProc(int code, IntPtr w, IntPtr l);
        [DllImport("user32.dll", SetLastError = true)] static extern IntPtr SetWindowsHookEx(int id, HookProc p, IntPtr module, uint thread);
        [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr h);
        [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr h, int code, IntPtr w, IntPtr l);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string name);
        static IntPtr hook;
        static volatile Action<POINT> onPress;
        // 훅은 전용 스레드에 둠. 시계가 바쁠 때 훅이 늦게 답하면 윈도우가 그 클릭을 건너뛰고 마우스도 버벅임
        static System.Windows.Threading.Dispatcher hookThread, ui;
        static readonly HookProc proc = (code, w, l) =>   // 정적 필드로 잡아 두어 수거되지 않게 함
        {
            int m = w.ToInt32();
            if (code >= 0 && (m == 0x201 || m == 0x204 || m == 0x207))
            {
                var at = (POINT)Marshal.PtrToStructure(l, typeof(POINT)); var f = onPress;
                if (f != null) ui.BeginInvoke(f, at);   // 훅은 바로 돌려줘야 하므로 처리는 나중에
            }
            return CallNextHookEx(IntPtr.Zero, code, w, l);
        };
        public static void WatchPresses(Action<POINT> f)
        {
            onPress = f;
            if (hookThread == null)
            {
                if (f == null) return;
                ui = System.Windows.Threading.Dispatcher.CurrentDispatcher;
                using (var ready = new System.Threading.ManualResetEventSlim())
                {
                    new System.Threading.Thread(() => { hookThread = System.Windows.Threading.Dispatcher.CurrentDispatcher; ready.Set(); System.Windows.Threading.Dispatcher.Run(); }) { IsBackground = true, Name = "Mouse hook" }.Start();
                    ready.Wait();
                }
            }
            hookThread.BeginInvoke((Action)(() =>
            {
                var on = onPress != null;
                if (on && hook == IntPtr.Zero) hook = SetWindowsHookEx(14, proc, GetModuleHandle(null), 0);
                else if (!on && hook != IntPtr.Zero) { UnhookWindowsHookEx(hook); hook = IntPtr.Zero; }
            }));
        }
    }

    /// 전역 단축키. 보통 Ctrl+Alt+키, 그 조합으로 글자를 입력하는 자판에서는 Shift 를 더해 입력을 막지 않는다
    static class HotKeys
    {
        static readonly System.Collections.Generic.Dictionary<char, bool> shift = new System.Collections.Generic.Dictionary<char, bool>();
        public static bool Shift(char k) => shift.TryGetValue(k, out var v) ? v : shift[k] = Native.AltGrTypes(k);
        public static string Label(char k) => (Shift(k) ? "Ctrl+Alt+Shift+" : "Ctrl+Alt+") + k;
        public static void Register(IntPtr h, int id, char k) => Native.RegisterHotKey(h, id, 1 | 2 | 0x4000 | (Shift(k) ? 4u : 0u), k);   // 누르고 있을 때 반복 안 함
    }
}
