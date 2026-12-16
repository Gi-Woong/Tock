using System;
using System.Drawing;
using System.Threading;
using System.Windows.Threading;
using Forms = System.Windows.Forms;

namespace Tock
{
    /// 트레이 아이콘. 아이콘을 바꾸는 호출은 탐색기가 답할 때까지 기다리므로, 시계가 같이 멈추지 않게 따로 된 스레드에서 다룸
    sealed class Tray
    {
        readonly Dispatcher ui = Dispatcher.CurrentDispatcher;
        readonly Icon main;
        readonly object gate = new object();
        Forms.NotifyIcon icon; Forms.Control post; Icon shown;   // 트레이 스레드에서만 씀
        Icon nextIcon; string nextText; bool waiting;            // gate 로 보호
        readonly Thread thread;

        public event Action LeftClick, RightClick, BalloonClick;

        public Tray(Icon main)
        {
            this.main = main;
            using (var ready = new ManualResetEventSlim())
            {
                thread = new Thread(() =>
                {
                    post = new Forms.Control(); var _ = post.Handle;
                    ready.Set();
                    icon = new Forms.NotifyIcon { Icon = main, Text = "Tock", Visible = true };
                    icon.MouseUp += (s, e) => { if (e.Button == Forms.MouseButtons.Left) Tell(LeftClick); else if (e.Button == Forms.MouseButtons.Right) Tell(RightClick); };
                    icon.BalloonTipClicked += (s, e) => Tell(BalloonClick);
                    Forms.Application.Run();
                    icon.Visible = false; icon.Dispose();
                }) { IsBackground = true, Name = "Tray" };
                thread.SetApartmentState(ApartmentState.STA);
                thread.Start();
                ready.Wait();
            }
        }
        void Tell(Action a) { if (a != null) ui.BeginInvoke(a); }

        /// custom 이 null 이면 앱 아이콘. 받은 아이콘은 여기서 치움. 밀려 있으면 마지막 것만 보여 줌
        public void Set(Icon custom, string text)
        {
            lock (gate)
            {
                if (nextIcon != null) Drop(nextIcon);
                nextIcon = custom ?? main; nextText = text;
                if (waiting) return;
                waiting = true;
            }
            post.BeginInvoke((Action)Show);
        }
        /// 글자만 바꿈
        public void SetText(string text)
        {
            lock (gate) { nextText = text; if (waiting) return; waiting = true; }
            post.BeginInvoke((Action)Show);
        }
        void Show()
        {
            Icon i; string t;
            lock (gate) { i = nextIcon; t = nextText; nextIcon = null; waiting = false; }
            if (icon.Text != t) icon.Text = t;
            if (i == null) return;
            icon.Icon = i;
            if (shown != null) Drop(shown);
            shown = i;
        }
        void Drop(Icon i) { if (i == main) return; Native.DestroyIcon(i.Handle); i.Dispose(); }

        public void Balloon(string title, string text) => post.BeginInvoke((Action)(() => Native.Balloon(icon, title, text)));

        /// 끄기 전에 아이콘을 치움. 탐색기가 답하지 않으면 1초만 기다림
        public void Close()
        {
            post.BeginInvoke((Action)Forms.Application.ExitThread);
            thread.Join(1000);
        }
    }
}
