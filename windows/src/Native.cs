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
        [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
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

        /// 포커스를 뺏지 않고 Alt+Tab 에도 안 나오는 창. clickThrough 면 클릭이 뒤 창으로 통과
        public static void MakeFloating(this Window w, bool clickThrough)
        {
            const int Ex = -20, Tool = 0x80, NoAct = 0x08000000, Trans = 0x20;
            var v = GetWindowLong(w.Handle(), Ex) | Tool | NoAct;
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
        /// 지금 눌려 있거나 지난 호출 이후 눌린 적이 있음 (폴링 사이의 짧은 클릭도 잡음)
        public static bool Clicked(int vk) => (GetAsyncKeyState(vk) & 0x8001) != 0;
    }
}
