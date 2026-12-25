using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;
using Microsoft.Win32;

namespace Tock
{
    static class Startup
    {
        const string Key = @"Software\Microsoft\Windows\CurrentVersion\Run";
        static string Command => "\"" + Assembly.GetExecutingAssembly().Location + "\"";
        public static bool On
        {
            get { using (var k = Registry.CurrentUser.OpenSubKey(Key)) return k?.GetValue("Tock") as string == Command; }
            set
            {
                using (var k = Registry.CurrentUser.CreateSubKey(Key))
                    if (value) k.SetValue("Tock", Command); else k.DeleteValue("Tock", false);
            }
        }
    }

    /// 설정·타이머 설정 창이 함께 쓰는 색과 컨트롤 모양
    sealed class Skin
    {
        public readonly bool Dark;
        public readonly Brush Bg, Card, Line, Text, Dim, Accent, Hover, Control;
        public Skin(bool? forceDark = null)
        {
            Dark = forceDark ?? IsDark();
            Bg = U.Hex(Dark ? 0x202020u : 0xF3F3F3).Brush(); Card = U.Hex(Dark ? 0x2B2B2Bu : 0xFFFFFF).Brush(); Line = U.Hex(Dark ? 0x3A3A3Au : 0xE5E5E5).Brush();
            Text = U.Hex(Dark ? 0xFFFFFFu : 0x1B1B1B).Brush(); Dim = U.Hex(Dark ? 0xA8A8A8u : 0x636363).Brush(); Accent = U.Hex(Dark ? 0x4CA6FFu : 0x0067C0).Brush();
            Hover = U.Hex(Dark ? 0x333333u : 0xE9E9E9).Brush(); Control = U.Hex(Dark ? 0x383838u : 0xFBFBFB).Brush();
        }
        static bool IsDark()
        {
            using (var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                return k?.GetValue("AppsUseLightTheme") is int v && v == 0;
        }

        // ---- 컨트롤 모양 ----

        public ResourceDictionary Styles()
        {
            string C(Brush b) => ((SolidColorBrush)b).Color.ToString();
            var x = @"<ResourceDictionary xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'>
<Style x:Key='Focus'><Setter Property='Control.Template'><Setter.Value><ControlTemplate><Border BorderBrush='#ACCENT' BorderThickness='2' CornerRadius='6' Margin='-3'/></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Switch' TargetType='ToggleButton'><Setter Property='FocusVisualStyle' Value='{StaticResource Focus}'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ToggleButton'>
 <Border x:Name='b' Width='42' Height='22' CornerRadius='11' Background='Transparent' BorderBrush='#DIM' BorderThickness='1'><Ellipse x:Name='k' Width='12' Height='12' Fill='#DIM' HorizontalAlignment='Left' Margin='4,0'/></Border>
 <ControlTemplate.Triggers><Trigger Property='IsChecked' Value='True'><Setter TargetName='b' Property='Background' Value='#ACCENT'/><Setter TargetName='b' Property='BorderBrush' Value='#ACCENT'/><Setter TargetName='k' Property='HorizontalAlignment' Value='Right'/><Setter TargetName='k' Property='Fill' Value='#CARD'/></Trigger></ControlTemplate.Triggers>
</ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Nav' TargetType='Button'><Setter Property='FocusVisualStyle' Value='{StaticResource Focus}'/><Setter Property='Foreground' Value='#TEXT'/><Setter Property='Margin' Value='0,0,0,3'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
 <Border x:Name='b' Background='{TemplateBinding Background}' CornerRadius='6' Padding='12,9,16,9'><ContentPresenter HorizontalAlignment='Left'/></Border>
 <ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Background' Value='#HOVER'/></Trigger></ControlTemplate.Triggers>
</ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Card' TargetType='Button'><Setter Property='FocusVisualStyle' Value='{StaticResource Focus}'/><Setter Property='Foreground' Value='#TEXT'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
 <Border Background='#CONTROL' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='2' CornerRadius='8' Padding='6'><ContentPresenter/></Border></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Plain' TargetType='Button'><Setter Property='FocusVisualStyle' Value='{StaticResource Focus}'/><Setter Property='Foreground' Value='#TEXT'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
 <Border x:Name='b' Background='#CONTROL' BorderBrush='#LINE' BorderThickness='1' CornerRadius='5' Padding='14,6'><ContentPresenter HorizontalAlignment='Center'/></Border>
 <ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Background' Value='#HOVER'/></Trigger><Trigger Property='IsEnabled' Value='False'><Setter TargetName='b' Property='Opacity' Value='0.45'/></Trigger></ControlTemplate.Triggers>
</ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ComboBoxItem'><Setter Property='Foreground' Value='#TEXT'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBoxItem'>
 <Border x:Name='b' Background='Transparent' CornerRadius='4' Padding='10,6' Margin='4,1'><ContentPresenter/></Border>
 <ControlTemplate.Triggers><Trigger Property='IsHighlighted' Value='True'><Setter TargetName='b' Property='Background' Value='#HOVER'/></Trigger><Trigger Property='IsSelected' Value='True'><Setter Property='FontWeight' Value='SemiBold'/><Setter Property='Foreground' Value='#ACCENT'/></Trigger></ControlTemplate.Triggers>
</ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Pick' TargetType='ComboBox'><Setter Property='FocusVisualStyle' Value='{StaticResource Focus}'/><Setter Property='Foreground' Value='#TEXT'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ComboBox'>
 <Grid>
  <ToggleButton Focusable='False' ClickMode='Press' IsChecked='{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}'><ToggleButton.Template><ControlTemplate TargetType='ToggleButton'>
   <Border x:Name='b' Background='#CONTROL' BorderBrush='#LINE' BorderThickness='1' CornerRadius='5'><Path Data='M0,0 L4,4 L8,0' Stroke='#DIM' StrokeThickness='1.3' HorizontalAlignment='Right' VerticalAlignment='Center' Margin='0,1,11,0'/></Border>
   <ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Background' Value='#HOVER'/></Trigger></ControlTemplate.Triggers></ControlTemplate></ToggleButton.Template></ToggleButton>
  <ContentPresenter Content='{TemplateBinding SelectionBoxItem}' ContentTemplate='{TemplateBinding SelectionBoxItemTemplate}' IsHitTestVisible='False' Margin='12,6,30,6' VerticalAlignment='Center'/>
  <Popup x:Name='PART_Popup' AllowsTransparency='True' Placement='Bottom' VerticalOffset='3' IsOpen='{TemplateBinding IsDropDownOpen}'>
   <Border Background='#CARD' BorderBrush='#LINE' BorderThickness='1' CornerRadius='7' Padding='0,4' MinWidth='{TemplateBinding ActualWidth}' MaxHeight='{TemplateBinding MaxDropDownHeight}'><ScrollViewer><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Contained'/></ScrollViewer></Border></Popup>
 </Grid></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Slide' TargetType='Slider'><Setter Property='FocusVisualStyle' Value='{StaticResource Focus}'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Slider'>
 <Grid Height='24' Background='Transparent'><Border Height='4' CornerRadius='2' Background='#LINE' VerticalAlignment='Center'/>
  <Track x:Name='PART_Track'>
   <Track.DecreaseRepeatButton><RepeatButton Command='Slider.DecreaseLarge' Focusable='False'><RepeatButton.Template><ControlTemplate><Grid Background='Transparent'><Border Height='4' CornerRadius='2' Background='#ACCENT' VerticalAlignment='Center'/></Grid></ControlTemplate></RepeatButton.Template></RepeatButton></Track.DecreaseRepeatButton>
   <Track.IncreaseRepeatButton><RepeatButton Command='Slider.IncreaseLarge' Focusable='False'><RepeatButton.Template><ControlTemplate><Border Background='Transparent'/></ControlTemplate></RepeatButton.Template></RepeatButton></Track.IncreaseRepeatButton>
   <Track.Thumb><Thumb><Thumb.Template><ControlTemplate><Grid Width='20' Height='20'><Ellipse Fill='#CARD' Stroke='#LINE'/><Ellipse Width='11' Height='11' Fill='#ACCENT'/></Grid></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
  </Track></Grid></ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Primary' TargetType='Button'><Setter Property='FocusVisualStyle' Value='{StaticResource Focus}'/><Setter Property='Foreground' Value='#CARD'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
 <Border x:Name='b' Background='#ACCENT' CornerRadius='5' Padding='16,7'><ContentPresenter HorizontalAlignment='Center'/></Border>
 <ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Opacity' Value='0.88'/></Trigger><Trigger Property='IsEnabled' Value='False'><Setter TargetName='b' Property='Opacity' Value='0.45'/></Trigger></ControlTemplate.Triggers>
</ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Chip' TargetType='Button'><Setter Property='FocusVisualStyle' Value='{StaticResource Focus}'/><Setter Property='Foreground' Value='#TEXT'/><Setter Property='FontSize' Value='12.5'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
 <Border x:Name='b' Background='#CONTROL' BorderBrush='#LINE' BorderThickness='1' CornerRadius='5' Padding='4,5'><ContentPresenter HorizontalAlignment='Center'/></Border>
 <ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Background' Value='#HOVER'/></Trigger></ControlTemplate.Triggers>
</ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='Field' TargetType='TextBox'><Setter Property='Foreground' Value='#TEXT'/><Setter Property='CaretBrush' Value='#TEXT'/><Setter Property='Template'><Setter.Value><ControlTemplate TargetType='TextBox'>
 <Border x:Name='b' Background='#CONTROL' BorderBrush='#LINE' BorderThickness='1' CornerRadius='5' Padding='8,6'><Grid><TextBlock x:Name='h' Text='{TemplateBinding Tag}' Foreground='#DIM' Margin='2,0' IsHitTestVisible='False' Visibility='Collapsed' TextTrimming='CharacterEllipsis'/><ScrollViewer x:Name='PART_ContentHost'/></Grid></Border>
 <ControlTemplate.Triggers><Trigger Property='Text' Value=''><Setter TargetName='h' Property='Visibility' Value='Visible'/></Trigger><Trigger Property='IsKeyboardFocused' Value='True'><Setter TargetName='b' Property='BorderBrush' Value='#ACCENT'/></Trigger></ControlTemplate.Triggers>
</ControlTemplate></Setter.Value></Setter></Style>
</ResourceDictionary>";
            foreach (var (k, b) in new[] { ("#ACCENT", Accent), ("#CARD", Card), ("#CONTROL", Control), ("#DIM", Dim), ("#TEXT", Text), ("#HOVER", Hover), ("#LINE", Line) }) x = x.Replace(k, C(b));
            return (ResourceDictionary)XamlReader.Parse(x);
        }
        /// 미리 알림을 고르는 버튼 (여러 개 선택)
        public Button PreAlertButton(Prefs p, ResourceDictionary res, Func<string> caption)
        {
            var b = new Button { Style = (Style)res["Plain"], Content = new TextBlock { Text = caption(), TextTrimming = TextTrimming.CharacterEllipsis } };
            b.Click += (s, e) =>
            {
                var m = new ContextMenu { FontFamily = Glyphs.Family(p.UiLang), FontSize = 13, PlacementTarget = b, Placement = PlacementMode.Bottom };
                foreach (var v in new[] { 30, 60, 120, 300, 600, 900 })
                {
                    var i = new MenuItem { Header = new TextBlock { Text = TimeFormat.Before(v) }, IsCheckable = true, IsChecked = p.PreAlerts.Contains(v), StaysOpenOnClick = true };
                    i.Click += (x, y) =>
                    {
                        p.PreAlerts = p.PreAlerts.Where(q => q != v).Concat(i.IsChecked ? new[] { v } : new int[0]).OrderByDescending(q => q).ToArray();
                        ((TextBlock)b.Content).Text = caption();
                    };
                    m.Items.Add(i);
                }
                m.IsOpen = true;
            };
            return b;
        }
        /// 칸보다 길면 글자를 줄임
        public static FrameworkElement Fit(string s, double size = 12.5) => new Viewbox { Stretch = Stretch.Uniform, StretchDirection = StretchDirection.DownOnly, Child = new TextBlock { Text = s, FontSize = size } };
        public static string PreAlertList(Prefs p) => string.Join(" · ", p.PreAlerts.OrderBy(v => v).Select(TimeFormat.Before));
    }

    sealed class SettingsWindow : Window
    {
        readonly Prefs p = Prefs.I;
        readonly StackPanel nav = new StackPanel { Margin = new Thickness(10, 14, 10, 10) };
        readonly StackPanel page = new StackPanel { Margin = new Thickness(24, 18, 24, 24) };
        readonly ScrollViewer scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false };
        readonly DispatcherTimer live = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(250) };
        readonly List<Action> refresh = new List<Action>();   // 값만 바뀐 경우: 컨트롤을 다시 만들지 않고 갱신
        public int Tab { get; private set; }
        string built;

        readonly Skin skin;
        readonly bool dark;
        readonly Brush bg, card, line, text, dim, accent, hover, control;

        public SettingsWindow() : this(null) { }
        public SettingsWindow(bool? forceDark)
        {
            skin = new Skin(forceDark);
            dark = skin.Dark; bg = skin.Bg; card = skin.Card; line = skin.Line; text = skin.Text; dim = skin.Dim; accent = skin.Accent; hover = skin.Hover; control = skin.Control;

            Width = 800; Height = 640; MinWidth = 720; MinHeight = 420;
            Background = bg; Foreground = text; FontSize = 14; UseLayoutRounding = true;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            using (var s = Res.Open("Tock.ico")) Icon = BitmapFrame.Create(s, BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
            Resources.MergedDictionaries.Add(skin.Styles());

            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto, MinWidth = 190 });
            g.ColumnDefinitions.Add(new ColumnDefinition());
            scroll.Content = page; Grid.SetColumn(scroll, 1);
            g.Children.Add(nav); g.Children.Add(scroll);
            Content = g;
            SourceInitialized += (s, e) => { int v = dark ? 1 : 0; Native.DwmSetWindowAttribute(this.Handle(), 20, ref v, 4); };
            p.Changed += Sync;
            live.Tick += (s, e) => { foreach (var a in refresh) a(); };
            live.Start();
            Closed += (s, e) => { p.Changed -= Sync; live.Stop(); };
            PreviewKeyDown += (s, e) => { if (e.Key == Key.Escape) Close(); };
            Sync();
        }

        public void Select(int tab) { Tab = tab; built = null; Sync(); scroll.ScrollToTop(); }

        /// 언어나 보이는 줄이 바뀔 때만 화면을 다시 만들고, 나머지는 값만 갱신 (슬라이더 드래그가 끊기지 않게)
        void Sync()
        {
            var key = string.Join("|", Tab, p.UiLang.Id, p.AppLang, p.H12, p.Seconds, p.ShowDate, p.AgendaInput, p.FlickHide, string.Join(",", p.Presets));
            if (key != built) { built = key; Build(); }
            foreach (var a in refresh) a();
        }

        static string T(string k) => L10n.Get(k);

        void Build()
        {
            refresh.Clear(); nav.Children.Clear(); page.Children.Clear();
            FontFamily = new FontFamily(p.UiLang.Fonts + ", Segoe UI");
            Language = XmlLanguage.GetLanguage(p.UiLang.Culture);
            var tabs = new[] { ("일반", "gear_alt"), ("언어 및 지역", "globe"), ("외관", "paintbrush"), ("타이머", "timer"), ("일정", "calendar"), ("단축키", "keyboard"), ("정보", "info_circle") };
            for (int i = 0; i < tabs.Length; i++)
            {
                var n = i; var on = i == Tab;
                var row = new StackPanel { Orientation = Orientation.Horizontal };
                var icon = Icons.View(tabs[i].Item2, 17, on ? accent : text, true);
                icon.Margin = new Thickness(0, 0, 12, 0);
                row.Children.Add(icon);
                row.Children.Add(new TextBlock { Text = T(tabs[i].Item1), VerticalAlignment = VerticalAlignment.Center, FontWeight = on ? FontWeights.SemiBold : FontWeights.Normal });
                var b = new Button { Content = row, Style = (Style)Resources["Nav"], Background = on ? hover : Brushes.Transparent };
                AutomationName(b, T(tabs[i].Item1));
                b.Click += (s, e) => Select(n);
                nav.Children.Add(b);
            }
            Title = "Tock — " + T(tabs[Tab].Item1);
            page.Children.Add(new TextBlock { Text = T(tabs[Tab].Item1), FontSize = 26, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 0, 0, 14) });
            new Action[] { General, Region, Appearance, TimerPage, AgendaPage, Shortcuts, About }[Tab]();
        }

        static void AutomationName(DependencyObject o, string n) => System.Windows.Automation.AutomationProperties.SetName(o, n);

        // ---- 줄 만들기 ----

        void Card(string title, string footer, params FrameworkElement[] rows)
        {
            if (title != null) page.Children.Add(new TextBlock { Text = title, FontWeight = FontWeights.SemiBold, Margin = new Thickness(2, 6, 0, 8) });
            var s = new StackPanel();
            foreach (var r in rows.Where(r => r != null))
            {
                if (s.Children.Count > 0) s.Children.Add(new Border { Height = 1, Background = line });
                s.Children.Add(r);
            }
            page.Children.Add(new Border { Background = card, BorderBrush = line, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(8), Child = s });
            page.Children.Add(new TextBlock { Text = footer ?? "", Foreground = dim, FontSize = 12.5, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(2, 8, 2, footer == null ? 4 : 16), Visibility = footer == null ? Visibility.Hidden : Visibility.Visible });
        }

        FrameworkElement Row(string label, FrameworkElement value)
        {
            var d = new DockPanel { MinHeight = 46, Margin = new Thickness(16, 3, 14, 3), LastChildFill = true };
            value.VerticalAlignment = VerticalAlignment.Center; value.HorizontalAlignment = HorizontalAlignment.Right;
            DockPanel.SetDock(value, Dock.Right);
            d.Children.Add(value);
            d.Children.Add(new TextBlock { Text = label, VerticalAlignment = VerticalAlignment.Center, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 0, 14, 0) });
            AutomationName(value, label);
            return d;
        }

        FrameworkElement Toggle(string label, Func<bool> get, Action<bool> set)
        {
            var t = new ToggleButton { Style = (Style)Resources["Switch"], IsChecked = get() };
            t.Click += (s, e) => { set(t.IsChecked == true); t.IsChecked = get(); };
            refresh.Add(() => { if (t.IsChecked != get()) t.IsChecked = get(); });
            return Row(label, t);
        }

        FrameworkElement Pick(string label, IEnumerable<(string id, string name)> items, Func<string> get, Action<string> set)
        {
            var c = new ComboBox { Style = (Style)Resources["Pick"], MinWidth = 150, MaxWidth = 340, MaxDropDownHeight = 360 };
            foreach (var i in items) c.Items.Add(new ComboBoxItem { Content = i.name, Tag = i.id });
            bool busy = false;
            void Show() { busy = true; c.SelectedItem = c.Items.Cast<ComboBoxItem>().FirstOrDefault(i => (string)i.Tag == get()) ?? c.Items[0]; busy = false; }
            Show();
            c.SelectionChanged += (s, e) => { if (!busy && c.SelectedItem is ComboBoxItem i) Dispatcher.BeginInvoke((Action)(() => set((string)i.Tag))); };
            c.PreviewMouseWheel += (s, e) => { if (!c.IsDropDownOpen) { e.Handled = true; scroll.ScrollToVerticalOffset(scroll.VerticalOffset - e.Delta / 2.0); } };
            refresh.Add(() => { if (!c.IsDropDownOpen) Show(); });
            return Row(label, c);
        }

        FrameworkElement Slide(string label, double lo, double hi, double step, string min, string max, Func<double> get, Action<double> set, Func<double, string> show)
        {
            var g = new Grid { Width = 372 };
            foreach (var w in new[] { 70.0, 170, 78, 54 }) g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(w) });
            TextBlock Lab(string s, int col, TextAlignment a, double size)
            {
                var t = new TextBlock { Text = s, Foreground = dim, FontSize = size, TextAlignment = a, VerticalAlignment = VerticalAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis };
                Grid.SetColumn(t, col); g.Children.Add(t); return t;
            }
            Lab(min, 0, TextAlignment.Right, 12).Margin = new Thickness(0, 0, 8, 0);
            Lab(max, 2, TextAlignment.Left, 12).Margin = new Thickness(8, 0, 0, 0);
            var v = Lab("", 3, TextAlignment.Right, 14);
            var sl = new Slider { Style = (Style)Resources["Slide"], Minimum = lo, Maximum = hi, SmallChange = step, LargeChange = step * 4, IsMoveToPointEnabled = true, VerticalAlignment = VerticalAlignment.Center };
            Grid.SetColumn(sl, 1); g.Children.Add(sl);
            AutomationName(sl, label);
            bool busy = false;
            void Show() { busy = true; sl.Value = U.Clamp(get(), lo, hi); v.Text = show(get()); busy = false; }
            Show();
            sl.ValueChanged += (s, e) => { if (!busy) { set(Math.Round(Math.Round(e.NewValue / step) * step, 4)); v.Text = show(get()); } };
            refresh.Add(() => { if (!sl.IsMouseCaptureWithin) Show(); });
            return Row(label, g);
        }

        FrameworkElement Value(string label, string value) => Row(label, new TextBlock { Text = value, Foreground = dim, TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Right, MaxWidth = 300 });

        /// 실제 시계와 같은 그림
        FrameworkElement Clock(double maxW, double maxH)
        {
            var v = new ClockView();
            refresh.Add(() =>
            {
                var t = new ClockTime(ClockTime.Now(p), p);
                var f = Math.Min(p.FontSize, 60);
                var l = new ClockLayout(p, t, f);
                var k = Math.Min(1, Math.Min(maxW / l.Width, maxH / l.Height));
                if (k < 1) l = new ClockLayout(p, t, f * k * .97);
                v.BackgroundOpacity = p.Opacity;
                v.Update(p, t, l);
            });
            return v;
        }

        // ---- 쪽 ----

        void General()
        {
            Card(null, T("시계가 보이지 않으면 Ctrl+Alt+T를 누르세요. Tock을 다시 실행하면 이 설정이 열립니다."),
                Toggle(T("로그인 시 열기"), () => Startup.On, v => Startup.On = v));
            var local = p.UiLang.Am != "AM";
            Card(T("시간"), null,
                Toggle(T("24시간제"), () => !p.H12, v => p.H12 = !v),
                p.H12 && local ? Pick(T("오전/오후 표기"), new[] { ("0", "AM / PM"), ("1", p.UiLang.Am + " / " + p.UiLang.Pm) }, () => p.LocalAmPm ? "1" : "0", v => p.LocalAmPm = v == "1") : null,
                Toggle(T("초 표시"), () => p.Seconds, v => p.Seconds = v),
                p.Seconds ? Toggle(T("밀리초 표시"), () => p.Millis, v => p.Millis = v) : null,
                Toggle(T("콜론 깜빡임"), () => p.BlinkColon, v => p.BlinkColon = v),
                Toggle(T("하루 진행률"), () => p.Progress, v => p.Progress = v));
            Card(T("표시"), T("화면 공유·녹화·스크린샷에 시계가 나오지 않습니다."),
                Toggle(T("화면 공유 및 녹화에서 가리기"), () => p.HideInShare, v => p.HideInShare = v));
        }

        void Region()
        {
            Card(null, null, Pick(T("앱 언어"), new[] { ("system", T("시스템 설정 따름")) }.Concat(Lang.All.Select(l => (l.Id, l.Native))), () => p.AppLang, v => p.AppLang = v));
            Card(null, T("다른 시간대를 고르면 시계 아래에 도시 코드가 함께 표시됩니다."),
                Pick(T("시간대"), new[] { ("", T("시스템 설정 따름")) }.Concat(Zone.Sorted(p.UiLang).Select(z => (z.Id, z.Label(p.UiLang)))), () => p.ZoneId, v => p.ZoneId = v),
                Padded(Row(T("미리보기"), Clock(300, 110))));
            Card(T("날짜"), p.ShowDate ? T("디지털 숫자 스타일에서는 영문과 숫자를 세그먼트로, 그 밖의 글자는 일반 서체로 같은 높이에 맞춰 표시합니다.") : null,
                Toggle(T("날짜 표시"), () => p.ShowDate, v => p.ShowDate = v),
                p.ShowDate ? Pick(T("형식"), ClockTime.Styles.Select(s => (s.id, ClockTime.StyleLabel(s.id))), () => p.DateStyle, v => p.DateStyle = v) : null,
                p.ShowDate ? Pick(T("언어"), new[] { ("app", T("앱 언어와 같게")) }.Concat(Lang.All.Select(l => (l.Id, l.Native))), () => p.DateLang, v => p.DateLang = v) : null,
                p.ShowDate ? Toggle(T("요일 표시"), () => p.ShowWeekday, v => p.ShowWeekday = v) : null);
        }
        static FrameworkElement Padded(FrameworkElement f) { f.Margin = new Thickness(16, 12, 14, 12); return f; }

        void Appearance()
        {
            var c = Clock(440, 130); c.HorizontalAlignment = HorizontalAlignment.Center; c.VerticalAlignment = VerticalAlignment.Center;
            page.Children.Add(new Border { Height = 160, CornerRadius = new CornerRadius(8), Margin = new Thickness(0, 0, 0, 14), Background = new LinearGradientBrush(U.Hex(0x2B3A55), U.Hex(0x4A5D7E), 90), Child = c });

            var themes = new UniformGrid { Columns = 4, Margin = new Thickness(10) };
            foreach (var t in Theme.All)
            {
                var l = new Layer { Height = 46, Margin = new Thickness(0, 0, 0, 6) };
                l.Draw = dc =>
                {
                    dc.DrawRoundedRectangle(t.Bg.Brush(), new Pen(line, 1), new Rect(0, 0, l.ActualWidth, l.ActualHeight), 6, 6);
                    var h = 20.0; GeometryGroup a = new GeometryGroup { FillRule = FillRule.Nonzero }, b = new GeometryGroup { FillRule = FillRule.Nonzero };
                    Seg.Paths("14:27", (l.ActualWidth - Seg.Width("14:27", h)) / 2, (l.ActualHeight - h) / 2, h, a, b);
                    dc.DrawGeometry(t.Fg.Alpha(t.Ghost).Brush(), null, b); dc.DrawGeometry(t.Fg.Brush(), null, a);
                };
                var name = new TextBlock { Text = t.Name, FontSize = 12.5, HorizontalAlignment = HorizontalAlignment.Center };
                var s = new StackPanel(); s.Children.Add(l); s.Children.Add(name);
                var b2 = new Button { Content = s, Style = (Style)Resources["Card"], Margin = new Thickness(4) };
                AutomationName(b2, t.Name);
                b2.Click += (x, e) => p.ThemeName = t.Name;
                refresh.Add(() => { var on = p.Theme == t; b2.BorderBrush = on ? accent : line; name.Foreground = on ? accent : text; l.InvalidateVisual(); });
                themes.Children.Add(b2);
            }
            Card(T("테마"), null, themes, Pick(T("숫자 스타일"), new[] { ("1", T("디지털")), ("0", "Pretendard") }, () => p.Digital ? "1" : "0", v => p.Digital = v == "1"));
            string Pct(double v) => Math.Round(v * 100) + "%";
            Card(T("크기 및 위치"), T("시계의 모서리나 가장자리를 드래그해도 크기를 바꿀 수 있습니다."),
                Slide(T("크기"), 16, 200, 1, T("작게"), T("크게"), () => p.FontSize, v => p.FontSize = v, v => Math.Round(v).ToString()),
                Slide(T("불투명도"), .2, 1, .01, T("투명"), T("불투명"), () => p.Opacity, v => p.Opacity = v, Pct),
                Toggle(T("화면 가장자리에 붙이기"), () => p.Snap, v => p.Snap = v),
                Toggle(T("화면 옆으로 던지면 숨기기"), () => p.FlickHide, v => p.FlickHide = v));
            var reset = new Button { Content = T("기본값으로 되돌리기"), Style = (Style)Resources["Plain"] };
            reset.Click += (s, e) => { p.GlowStrength = 1; p.GhostScale = Prefs.DefaultGhost; p.LetterSpacing = Prefs.DefaultSpacing; p.Opacity = .94; };
            refresh.Add(() => reset.IsEnabled = !(p.GlowStrength == 1 && p.GhostScale == Prefs.DefaultGhost && Math.Abs(p.LetterSpacing - Prefs.DefaultSpacing) < .005 && Math.Abs(p.Opacity - .94) < .005));
            Card(T("디스플레이 효과"), T("네온은 숫자 주변으로 번지는 빛, 꺼진 세그먼트는 숫자 뒤에 희미하게 비치는 8 모양의 진하기입니다."),
                Slide(T("네온"), 0, 2, .05, T("끔"), T("강하게"), () => p.GlowStrength, v => p.GlowStrength = v, Pct),
                Slide(T("꺼진 세그먼트"), 0, 3, .05, T("숨김"), T("진하게"), () => p.GhostScale, v => p.GhostScale = v, Pct),
                Slide(T("자간"), -.2, .5, .01, T("좁게"), T("넓게"), () => p.LetterSpacing, v => p.LetterSpacing = v, v => (v > 0 ? "+" : "") + Math.Round(v * 100)),
                Row("", reset));
        }

        void TimerPage()
        {
            string Cap() => p.PreAlerts.Length == 0 ? T("끔") : Skin.PreAlertList(p);
            var pre = skin.PreAlertButton(p, Resources, Cap); pre.MaxWidth = 340;
            refresh.Add(() => ((TextBlock)pre.Content).Text = Cap());
            // 끄는 동안 계속 울리지 않게, 값이 멈추면 한 번 들려줌
            var preview = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(250) };
            preview.Tick += (s, e) => { preview.Stop(); Sounds.Play(p.TimerSound, p.TimerVolume); };
            var volume = Slide(T("소리 크기"), 0, 1, .05, "0", "100", () => p.TimerVolume, v => { if (v == p.TimerVolume) return; p.TimerVolume = v; preview.Stop(); preview.Start(); }, v => Math.Round(v * 100) + "%");
            void VolumeOn() { volume.IsEnabled = Sounds.HasVolume(p.TimerSound); volume.Opacity = volume.IsEnabled ? 1 : .45; }
            VolumeOn(); refresh.Add(VolumeOn);
            Card(T("타이머"), T("타이머 시간보다 긴 미리 알림은 건너뜁니다. 끝난 알림은 시계 클릭이나 ⌥⌘E로 끕니다."),
                Toggle(T("밀리초 표시"), () => p.TimerMillis, v => p.TimerMillis = v),
                Row(T("끝나기 전 알림"), pre),
                Pick(T("끝날 때 소리"), Sounds.All.Select(s => (s.id, T(s.label))), () => p.TimerSound, v => { p.TimerSound = v; Sounds.Play(v, p.TimerVolume); }),
                volume,
                Toggle(T("소리 반복 (최대 1분)"), () => p.SoundRepeat, v => p.SoundRepeat = v),
                Toggle(T("알림 센터에 알림"), () => p.TimerNotify, v => p.TimerNotify = v),
                Toggle(T("끝나면 시계 깜빡임"), () => p.TimerFlash, v => p.TimerFlash = v),
                Toggle(T("끝난 뒤 초과 시간 표시"), () => p.TimerOvertime, v => p.TimerOvertime = v));

            var chips = new UniformGrid { Columns = 4, Margin = new Thickness(12, 12, 12, 8) };
            foreach (var v in p.Presets)
            {
                var d = new DockPanel();
                var x = new Button { Content = Icons.View("xmark", 9, dim), Style = (Style)Resources["Nav"], Margin = new Thickness(0), Width = 26, Height = 26, Cursor = Cursors.Hand };
                x.Template = (ControlTemplate)XamlReader.Parse("<ControlTemplate xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' TargetType='Button'><Border Background='Transparent'><ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/></Border></ControlTemplate>");
                AutomationName(x, TimeFormat.Spoken(v) + " ×");
                x.Click += (s, e) => p.Presets = p.Presets.Where(q => q != v).ToArray();
                DockPanel.SetDock(x, Dock.Right); d.Children.Add(x);
                var name = Skin.Fit(TimeFormat.Spoken(v)); name.VerticalAlignment = VerticalAlignment.Center; name.HorizontalAlignment = HorizontalAlignment.Left; name.Margin = new Thickness(9, 0, 0, 0); d.Children.Add(name);
                chips.Children.Add(new Border { Background = control, BorderBrush = line, BorderThickness = new Thickness(1), CornerRadius = new CornerRadius(5), Margin = new Thickness(4), Child = d });
            }
            var add = new DockPanel { Margin = new Thickness(16, 10, 14, 10) };
            var field = new TextBox { Style = (Style)Resources["Field"], Tag = T("예: 5, 1:30, 1h30, 2d3h") };
            AutomationName(field, T("프리셋"));
            var ok = new Button { Content = T("추가"), Style = (Style)Resources["Plain"], Margin = new Thickness(8, 0, 0, 0), IsEnabled = false };
            void Add()
            {
                if (!(TimeFormat.Parse(field.Text) is double v)) return;
                field.Text = "";
                p.Presets = p.Presets.Concat(new[] { Math.Max(1, (int)Math.Round(v)) }).Distinct().OrderBy(q => q).ToArray();
            }
            field.TextChanged += (s, e) => ok.IsEnabled = TimeFormat.Parse(field.Text) != null;
            field.KeyDown += (s, e) => { if (e.Key == Key.Enter) { e.Handled = true; Add(); } };
            ok.Click += (s, e) => Add();
            DockPanel.SetDock(ok, Dock.Right); add.Children.Add(ok); add.Children.Add(field);
            Card(T("프리셋"), T("최대 99일 23:59:59까지. 숫자만 쓰면 분, 1:30은 1분 30초입니다."), p.Presets.Length > 0 ? chips : null, add);

            Card(T("스톱워치"), null,
                Toggle(T("1/100초 표시"), () => p.StopwatchCentis, v => p.StopwatchCentis = v),
                Toggle(T("LAP 목록 표시"), () => p.LapsVisible, v => p.LapsVisible = v));
            Card(T("트레이 아이콘"), null, Toggle(T("트레이 아이콘에 남은 시간 표시"), () => p.TrayRemaining, v => p.TrayRemaining = v));
        }

        void AgendaPage()
        {
            Card(null, T("24시간 안에 시작하는 일정을 시계 아래에 표시합니다. 일정은 이 PC에만 저장됩니다."),
                Toggle(T("시계에 다음 일정 표시"), () => p.ShowAgenda, v => p.ShowAgenda = v),
                Toggle(T("진행 중인 일정의 남은 시간 표시"), () => p.AgendaCurrent, v => p.AgendaCurrent = v),
                Pick(T("남은 시간 형식"), new[] { ("0", TimeFormat.Spoken(5520)), ("1", "1:32") }, () => p.AgendaDigits ? "1" : "0", v => p.AgendaDigits = v == "1"),
                Toggle(T("남은 시간에 초 표시"), () => p.AgendaSeconds, v => p.AgendaSeconds = v),
                Toggle(T("시계 아래 일정 입력란"), () => p.AgendaInput, v => p.AgendaInput = v),
                p.AgendaInput ? Slide(T("일정 글자 크기"), .6, 2, .1, T("작게"), T("크게"), () => p.AgendaScale, v => p.AgendaScale = v, v => Math.Round(v * 100) + "%") : null);

            var agenda = Agenda.I;
            var box = new StackPanel { Margin = new Thickness(16, 10, 14, 10) };
            var top = new DockPanel();
            var field = new TextBox { Style = (Style)Resources["Field"], Tag = Agenda.Example, MaxLength = 300 };
            AutomationName(field, T("일정 적기…"));
            var ok = new Button { Content = T("추가"), Style = (Style)Resources["Plain"], Margin = new Thickness(8, 0, 0, 0), IsEnabled = false };
            var note = new TextBlock { Foreground = dim, FontSize = 12.5, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(2, 6, 0, 0) };
            void Check()
            {
                var q = Agenda.Parse(field.Text);
                ok.IsEnabled = q != null;
                note.Text = q != null ? "= " + Agenda.Describe(q) : field.Text.Trim() == "" ? T("시각과 이름을 적으세요. 날짜가 없으면 오늘, 지난 시각이면 내일입니다.") : Agenda.Why(field.Text);
            }
            void Add()
            {
                if (!(Agenda.Parse(field.Text) is Agenda.Parsed q)) return;
                field.Text = "";
                agenda.Add(q.Title, q.Start, q.End); p.ShowAgenda = true;
            }
            field.TextChanged += (s, e) => Check();
            field.KeyDown += (s, e) => { if (e.Key == Key.Enter) { e.Handled = true; Add(); } };
            ok.Click += (s, e) => Add();
            DockPanel.SetDock(ok, Dock.Right); top.Children.Add(ok); top.Children.Add(field);
            box.Children.Add(top); box.Children.Add(note);
            Check();

            var list = new StackPanel();
            string shown = null;
            refresh.Add(() =>
            {
                var key = p.H12 + "|" + p.ZoneId + ClockTime.Now(p).Date.Ticks + string.Join("|", agenda.Items.Select(e => e.Id + e.Title + e.Start));
                if (key == shown) return;
                shown = key; list.Children.Clear();
                foreach (var e in agenda.Items)
                {
                    var x = new Button { Content = T("삭제"), Style = (Style)Resources["Plain"], FontSize = 12.5, VerticalAlignment = VerticalAlignment.Center };
                    AutomationName(x, T("삭제") + " " + e.Title);
                    x.Click += (s, a) => agenda.Remove(e.Id);
                    var when = new TextBlock { Text = Agenda.When(e.Start), Foreground = dim, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(2, 0, 12, 0) };
                    var d = new DockPanel { Margin = new Thickness(0, 8, 0, 0) };
                    DockPanel.SetDock(x, Dock.Right); DockPanel.SetDock(when, Dock.Left);
                    d.Children.Add(x); d.Children.Add(when);
                    d.Children.Add(new TextBlock { Text = Agenda.Name(e), TextTrimming = TextTrimming.CharacterEllipsis, VerticalAlignment = VerticalAlignment.Center, ToolTip = e.Title, Margin = new Thickness(0, 0, 10, 0) });
                    list.Children.Add(d);
                }
            });
            box.Children.Add(list);
            Card(T("직접 적은 일정"), null, box);
        }

        void Shortcuts()
        {
            FrameworkElement Keys(string label, char k)
            {
                var s = new StackPanel { Orientation = Orientation.Horizontal };
                foreach (var t in HotKeys.Label(k).Split('+'))
                    s.Children.Add(new Border { MinWidth = 26, Height = 24, Padding = new Thickness(7, 0, 7, 0), Margin = new Thickness(4, 0, 0, 0), CornerRadius = new CornerRadius(4), BorderThickness = new Thickness(1), BorderBrush = line, Background = control,
                        Child = new TextBlock { Text = t, FontSize = 12, FontFamily = new FontFamily("Segoe UI"), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center } });
                return Row(label, s);
            }
            Card(T("전역 단축키"), null, Keys(T("시계 표시 / 숨기기"), 'T'), Keys(T("초 표시 켜기/끄기"), 'S'), Keys(T("위치 고정 (클릭 통과)"), 'L'), Keys(T("하루 진행률 켜기/끄기"), 'P'), Keys(T("전체화면 시계"), 'F'),
                Keys(T("모드 바꾸기 (시계 · 타이머 · 스톱워치)"), 'M'), Keys(T("시작 / 일시정지"), 'G'), Keys(T("LAP · 초기화 · 알림 끄기"), 'E'));
            Card(T("시계 위 마우스 조작"), null,
                Value(T("클릭"), T("창 버튼 표시")), Value(T("더블클릭"), T("초 표시 켜기/끄기") + " · " + T("타이머·스톱워치: 시작/일시정지")), Value(T("가장자리·모서리 드래그"), T("크기 조절")),
                Value(T("스크롤"), T("크기") + " ±10%"), Value("Alt + " + T("스크롤"), T("불투명도") + " ±10%"),
                Value(T("드래그"), T("이동 (가장자리에 붙음)")), Value("Ctrl + " + T("드래그"), T("스냅 없이 이동")), p.FlickHide ? Value(T("화면 옆으로 던지기"), T("시계 숨기기")) : null, Value("Ctrl +  ·  Ctrl −  ·  Ctrl 0", T("일정 글자 크기")),
                Value(T("초록 버튼"), T("전체화면 시계")), Value(T("우클릭"), T("빠른 설정 메뉴")));
        }

        void About()
        {
            var s = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(20, 28, 20, 28) };
            BitmapImage img = new BitmapImage();
            using (var r = Res.Open("icon.png")) { img.BeginInit(); img.CacheOption = BitmapCacheOption.OnLoad; img.DecodePixelWidth = 192; img.StreamSource = r; img.EndInit(); }
            var im = new Image { Source = img, Width = 96, Height = 96 };
            RenderOptions.SetBitmapScalingMode(im, BitmapScalingMode.HighQuality);
            s.Children.Add(im);
            void Line(string t, double size, Brush b, FontWeight w, double top) => s.Children.Add(new TextBlock { Text = t, FontSize = size, Foreground = b, FontWeight = w, Margin = new Thickness(0, top, 0, 0), HorizontalAlignment = HorizontalAlignment.Center, TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Center });
            Line("Tock", 26, text, FontWeights.Bold, 8);
            Line(T("버전") + " " + Assembly.GetExecutingAssembly().GetName().Version.ToString(3), 14, dim, FontWeights.Normal, 2);
            Line(T("항상 위에 떠 있는 디지털 시계"), 14, text, FontWeights.Normal, 10);
            Line(T("아이콘") + ": Framework7 Icons — MIT License", 12, dim, FontWeights.Normal, 20);
            Line(T("서체") + ": Pretendard — SIL Open Font License 1.1", 12, dim, FontWeights.Normal, 3);
            var link = new Hyperlink(new Run("github.com/Gi-Woong/Tock")) { Foreground = accent };
            link.Click += (x, e) => System.Diagnostics.Process.Start("https://github.com/Gi-Woong/Tock");
            var tb = new TextBlock(link) { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 14, 0, 0), FontSize = 13 };
            s.Children.Add(tb);
            Card(null, null, s);
        }
    }
}
