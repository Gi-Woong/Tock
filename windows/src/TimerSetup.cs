using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;

namespace Tock
{
    /// 타이머 시간 입력 (시계 바로 아래에 뜨고 바깥을 누르면 닫힘)
    sealed class TimerSetupWindow : Window
    {
        readonly Prefs p = Prefs.I;
        readonly TextBox field;
        readonly TextBlock hint;
        readonly Button start;
        bool closing;

        public TimerSetupWindow(bool? dark = null)
        {
            var skin = new Skin(dark); string T(string k) => L10n.Get(k);
            Title = "Tock — " + T("타이머"); WindowStyle = WindowStyle.None; AllowsTransparency = true; Background = Brushes.Transparent;
            ResizeMode = ResizeMode.NoResize; ShowInTaskbar = false; Topmost = true; SizeToContent = SizeToContent.WidthAndHeight; WindowStartupLocation = WindowStartupLocation.Manual;
            FontFamily = new FontFamily(p.UiLang.Fonts + ", Segoe UI"); FontSize = 13.5; Foreground = skin.Text; UseLayoutRounding = true;
            Language = XmlLanguage.GetLanguage(p.UiLang.Culture);
            Resources.MergedDictionaries.Add(skin.Styles());

            var s = new StackPanel { Width = 340 };
            field = new TextBox { Style = (Style)Resources["Field"], FontSize = 17, Tag = T("예: 5, 1:30, 1h30, 2d3h"), Text = TimeFormat.Text(TimerEngine.I.Duration) };
            System.Windows.Automation.AutomationProperties.SetName(field, T("타이머"));
            hint = new TextBlock { FontSize = 12, Margin = new Thickness(2, 6, 0, 2), TextWrapping = TextWrapping.Wrap };
            s.Children.Add(field); s.Children.Add(hint);

            void Chips(string title, IEnumerable<int> values)
            {
                s.Children.Add(new TextBlock { Text = title, FontSize = 12, Foreground = skin.Dim, Margin = new Thickness(2, 10, 0, 4) });
                var g = new UniformGrid { Columns = 3, Margin = new Thickness(-3) };
                foreach (var v in values)
                {
                    var b = new Button { Style = (Style)Resources["Chip"], Margin = new Thickness(3), Content = Skin.Fit(TimeFormat.Spoken(v)) };
                    b.Click += (x, e) => Begin(v);
                    g.Children.Add(b);
                }
                s.Children.Add(g);
            }
            if (p.Presets.Length > 0) Chips(T("프리셋"), p.Presets);
            if (p.Recents.Length > 0) Chips(T("최근"), p.Recents);

            string Cap() => p.PreAlerts.Length == 0 ? T("미리 알림 없음") : T("미리 알림") + " " + Skin.PreAlertList(p);
            var pre = skin.PreAlertButton(p, Resources, Cap); pre.HorizontalAlignment = HorizontalAlignment.Left; pre.Margin = new Thickness(0, 14, 0, 0); pre.MaxWidth = 340;
            s.Children.Add(pre);

            var row = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right, Margin = new Thickness(0, 12, 0, 0) };
            var cancel = new Button { Style = (Style)Resources["Plain"], Content = T("취소"), IsCancel = true, Margin = new Thickness(0, 0, 8, 0) };
            start = new Button { Style = (Style)Resources["Primary"], Content = T("시작"), IsDefault = true };
            cancel.Click += (x, e) => Dismiss();
            start.Click += (x, e) => { if (Value() is double v) Begin(v); };
            row.Children.Add(cancel); row.Children.Add(start); s.Children.Add(row);

            void Check()
            {
                var v = TimeFormat.Parse(field.Text); var bad = v == null && field.Text.Trim() != "";
                hint.Text = v is double d ? "= " + TimeFormat.Spoken((long)Math.Round(d)) : T(bad ? "알 수 없는 형식" : "숫자만 쓰면 분, 1:30은 1분 30초");
                hint.Foreground = bad ? U.Hex(skin.Dark ? 0xFF8A80u : 0xC42B1C).Brush() : skin.Dim;
                start.IsEnabled = !bad;
            }
            field.TextChanged += (x, e) => Check();
            Check();

            Content = new Border { Background = skin.Card, BorderBrush = skin.Line, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(10), Padding = new Thickness(16), Child = s };
            PreviewKeyDown += (x, e) => { if (e.Key == Key.Escape) { e.Handled = true; Dismiss(); } };
            Deactivated += (x, e) => Dismiss();
        }

        double? Value() => field.Text.Trim() == "" ? TimerEngine.I.Duration : TimeFormat.Parse(field.Text);
        void Begin(double v) { Dismiss(); TimerEngine.I.SetDuration(v, true); }
        // 닫히는 중에 Deactivated 가 와서 Close 를 또 부르면 예외가 나므로, 어떤 경로로 닫혀도 먼저 표시
        protected override void OnClosing(System.ComponentModel.CancelEventArgs e) { closing = true; base.OnClosing(e); }
        void Dismiss() { if (closing) return; closing = true; Close(); }

        public void ShowNear(Window clock)
        {
            this.ExcludeFromCapture(p.HideInShare);
            (clock as ClockWindow)?.Unstash(false);
            var f = clock.Frame(); var a = Native.WorkArea(clock.Handle());
            this.MoveTo(f.L, f.B);   // 시계와 같은 화면의 배율로 크기를 재도록 먼저 옮김
            Show(); UpdateLayout();
            var w = this.Frame(); var gap = (int)(8 * this.Dpi());
            var y = f.B + gap;
            if (y + w.H > a.B) y = f.T - gap - w.H;
            this.MoveTo(Math.Max(a.L, Math.Min((f.L + f.R - w.W) / 2, a.R - w.W)), Math.Max(a.T, Math.Min(y, a.B - w.H)));
            Activate(); Native.SetForegroundWindow(this.Handle());
            field.Focus(); field.SelectAll();
        }
    }
}
