using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Tock
{
    /// 시계를 화면 옆으로 던져 숨기기 (PIP 처럼). 쪽: -1 왼쪽, 1 오른쪽, 0 아님
    static class Stash
    {
        const double MinSpeed = 800, Reach = .3;   // 96 DPI 픽셀/초 · 놓은 뒤 이만큼(초) 더 미끄러진다고 봄

        /// 미끄러져 가운데가 화면 끝을 넘을 만큼 던졌거나, 이미 절반 넘게 밀어 넣었을 때. vx·vy: 물리 픽셀/초
        public static int Side(Native.RECT f, Native.RECT a, double vx, double vy, double dpi)
        {
            var mid = (f.L + f.R) / 2.0;
            if (mid > a.R) return 1;
            if (mid < a.L) return -1;
            if (Math.Abs(vx) < MinSpeed * dpi || Math.Abs(vx) <= Math.Abs(vy) * 1.2) return 0;
            mid += vx * Reach;
            return mid > a.R ? 1 : mid < a.L ? -1 : 0;
        }
    }

    /// 끄는 동안의 마지막 움직임으로 놓는 순간의 속도를 잼 (시각은 초)
    sealed class FlickMeter
    {
        readonly List<(double t, int x, int y)> s = new List<(double, int, int)>();
        public void Reset() => s.Clear();
        public void Add(int x, int y, double t) { s.Add((t, x, y)); s.RemoveAll(v => t - v.t > .12); }
        /// 멈췄다가 놓으면 0
        public (double x, double y) Velocity(double t)
        {
            if (s.Count < 2) return (0, 0);
            var a = s[0]; var b = s[s.Count - 1]; var d = b.t - a.t;
            return t - b.t >= .1 || d <= .005 ? (0, 0) : ((b.x - a.x) / d, (b.y - a.y) / d);
        }
    }

    /// 화면 끝에 남는 손잡이. 누르거나 안쪽으로 당기면 시계가 나오고, 위아래로 끌면 자리를 옮김
    sealed class StashTab : FloatingWindow
    {
        public const double TabWidth = 22;
        readonly Border plate = new Border();
        readonly Polyline arrow = new Polyline { StrokeThickness = 2, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
        public event Action Release;
        /// 처음 자리부터 위아래로 끈 거리(물리 픽셀), 놓았는지
        public event Action<int, bool> Moved;
        int side = 1; bool down, moving; Native.POINT start;

        public StashTab()
        {
            plate.Child = arrow; Content = plate;
            plate.MouseEnter += (s, e) => Look();
            plate.MouseLeave += (s, e) => Look();
            plate.MouseLeftButtonDown += (s, e) => { e.Handled = true; down = true; moving = false; start = Native.Cursor(); plate.CaptureMouse(); };
            plate.MouseMove += (s, e) =>
            {
                if (!down) return;
                var c = Native.Cursor(); int dx = c.X - start.X, dy = c.Y - start.Y; var d = this.Dpi();
                if (!moving && -dx * side > 16 * d) { End(); Release?.Invoke(); return; }
                if (moving || Math.Abs(dy) > 4 * d) { moving = true; Moved?.Invoke(dy, false); }
            };
            plate.MouseLeftButtonUp += (s, e) =>
            {
                e.Handled = true;
                if (!down) return;
                var was = moving; End();
                if (was) Moved?.Invoke(Native.Cursor().Y - start.Y, true);
                else if (this.Frame().Has(Native.Cursor())) Release?.Invoke();
            };
            plate.LostMouseCapture += (s, e) => { down = false; Look(); };
        }
        void End() { down = moving = false; plate.ReleaseMouseCapture(); }

        public void Update(int side)
        {
            this.side = side;
            arrow.Points = side > 0 ? new PointCollection { new Point(5, 0), new Point(0, 6), new Point(5, 12) } : new PointCollection { new Point(0, 0), new Point(5, 6), new Point(0, 12) };
            plate.CornerRadius = side > 0 ? new CornerRadius(9, 0, 0, 9) : new CornerRadius(0, 9, 9, 0);
            plate.BorderThickness = side > 0 ? new Thickness(1, 1, 0, 1) : new Thickness(0, 1, 1, 1);
            plate.ToolTip = L10n.Get("시계 꺼내기");
            System.Windows.Automation.AutomationProperties.SetName(plate, L10n.Get("시계 꺼내기"));
            Look();
        }
        void Look()
        {
            var th = Prefs.I.Theme; var on = plate.IsMouseOver;
            plate.Background = th.Bg.Alpha(on ? 1 : Math.Max(Prefs.I.Opacity, .7)).Brush();
            plate.BorderBrush = th.Fg.Alpha(on ? .7 : .35).Brush();
            arrow.Stroke = th.Fg.Alpha(on ? 1 : .8).Brush();
        }
    }
}
