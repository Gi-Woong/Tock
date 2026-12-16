using System;
using System.Diagnostics;
using System.IO;
using System.Threading;
using System.Windows.Threading;

namespace Tock
{
    /// 검사용(--watchdog): 화면을 그리는 스레드가 1초 넘게 멈추면 그때 하던 일을 stall.log 에 남김
    static class Watchdog
    {
        public static void Start()
        {
            var ui = Thread.CurrentThread; var log = Path.Combine(Prefs.Dir, "stall.log"); long beat = Stopwatch.GetTimestamp();
            var t = new DispatcherTimer(DispatcherPriority.Background) { Interval = TimeSpan.FromMilliseconds(100) };
            t.Tick += (s, e) => Interlocked.Exchange(ref beat, Stopwatch.GetTimestamp());
            t.Start();
            double Gap() => (Stopwatch.GetTimestamp() - Interlocked.Read(ref beat)) / (double)Stopwatch.Frequency;
            new Thread(() =>
            {
                while (true)
                {
                    Thread.Sleep(100);
                    if (Gap() < 1) continue;
                    StackTrace at = null;
#pragma warning disable 618
                    ui.Suspend(); try { at = new StackTrace(ui, false); } catch (ThreadStateException) { } finally { ui.Resume(); }
#pragma warning restore 618
                    var worst = 0.0; double g; while ((g = Gap()) >= .5) { worst = g; Thread.Sleep(20); }
                    File.AppendAllText(log, "STALL " + worst.ToString("0.0") + " s\r\n" + at + "\r\n");
                }
            }) { IsBackground = true, Priority = ThreadPriority.AboveNormal }.Start();
        }
    }
}
