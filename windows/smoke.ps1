# 실제 앱을 띄워 클릭·드래그·크기 조절·전체화면·설정을 조작하고 화면을 저장한다.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class W {
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L,T,Rt,B; }
  delegate bool E(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(E e, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint f, int x, int y, int d, IntPtr e);
  [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, IntPtr e);
  public static List<string> Rects(int pid) { var o = new List<string>(); EnumWindows((h,l)=>{ uint p; GetWindowThreadProcessId(h, out p); R r; if (p==pid && IsWindowVisible(h) && GetWindowRect(h, out r) && r.Rt-r.L>20) o.Add(r.L+","+r.T+","+(r.Rt-r.L)+","+(r.B-r.T)); return true; }, IntPtr.Zero); return o; }
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  public static int Front() { uint p; GetWindowThreadProcessId(GetForegroundWindow(), out p); return (int)p; }
  public static void Move(int x,int y){ SetCursorPos(x,y); mouse_event(1,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60);}
  public static void Down(){ mouse_event(2,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60);} public static void Up(){ mouse_event(4,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60);}
  public static void Glide(int x,int y,int dx,int n){ for(int k=1;k<=n;k++){ SetCursorPos(x+dx*k/n,y); mouse_event(1,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(10);} }
  [DllImport("ntdll.dll")] static extern int NtSuspendProcess(IntPtr h); [DllImport("ntdll.dll")] static extern int NtResumeProcess(IntPtr h);
  public static int Freeze(IntPtr h, bool on) { return on ? NtSuspendProcess(h) : NtResumeProcess(h); }
  public static void FastUp(){ mouse_event(4,0,0,0,IntPtr.Zero); }
  public static void Wheel(int d){ mouse_event(0x800,0,0,d,IntPtr.Zero); System.Threading.Thread.Sleep(80);}
  public static void Right(){ mouse_event(8,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60); mouse_event(16,0,0,0,IntPtr.Zero);}
  public static void Keys(params byte[] k){ foreach(var x in k) keybd_event(x,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60); for(int i=k.Length-1;i>=0;i--) keybd_event(k[i],0,2,IntPtr.Zero);}
}
'@
New-Item shots -ItemType Directory -Force | Out-Null
$exe = (Resolve-Path out/Tock.exe).Path
$cfg = "$env:APPDATA\Tock"; New-Item $cfg -ItemType Directory -Force | Out-Null
"hideInScreenShare=0`nagendaInput=0`nshowDate=1`nfontSize=70`nappLang=ko`ndateLang=en" | Set-Content "$cfg\settings.ini" -Encoding ascii
$script:n = 0
function Shot($name) { $b = [Windows.Forms.SystemInformation]::VirtualScreen; $i = New-Object Drawing.Bitmap $b.Width, $b.Height; $g = [Drawing.Graphics]::FromImage($i); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $i.Save("$pwd\shots\live-$name.png"); $g.Dispose(); $i.Dispose() }
function Say($m) { Write-Host $m; Add-Content shots/smoke.txt $m }
function Rects { [W]::Rects($app.Id) }
function Clock { $r = @(Rects | ForEach-Object { ,([int[]]($_ -split ',')) } | Sort-Object { $_[2] * $_[3] } -Descending); ,$r[0] }
function Expect($ok, $m) { if ($ok) { Say "ok   $m" } else { Say "FAIL $m"; $script:n++ } }
$app = Start-Process $exe -PassThru; Start-Sleep 4
if ($app.HasExited) { Say "exit $($app.ExitCode)"; Get-Content "$cfg\crash.log" | ForEach-Object { Say $_ } }
Expect (-not $app.HasExited) 'app running'
$c = Clock; Say "clock $c"; Expect (@(Rects).Count -eq 1) 'only the clock is visible'
[W]::Move(300, 500); Start-Sleep 1; Shot 'start'
# 드래그해서 가운데로
[W]::Move($c[0]+60, $c[1]+60); [W]::Down(); foreach ($k in 1..10) { [W]::Move($c[0]+60-30*$k, $c[1]+60+20*$k) }; [W]::Up(); Start-Sleep 1
$d = Clock; Say "after drag $d"; Expect ([Math]::Abs($d[0]-($c[0]-300)) -le 2 -and [Math]::Abs($d[1]-($c[1]+200)) -le 2) 'drag moves the clock'
# 클릭 → 캡슐과 툴바
[W]::Move($d[0]+80, $d[1]+60); [W]::Down(); [W]::Up(); Start-Sleep 1
$r = Rects; Say ("click: " + ($r -join ' | ')); Expect ($r.Count -eq 3) 'click shows capsule and toolbar'
$small = $r | ForEach-Object { ,([int[]]($_ -split ',')) } | Where-Object { $_[3] -lt 60 }
Expect ($small.Count -eq 2 -and $small[0][1] -eq $small[1][1] -and $small[0][3] -eq $small[1][3]) 'capsule and toolbar share one row'
Shot 'row'
# 오른쪽 아래 모서리로 크기 조절
$x = $d[0]+$d[2]-3; $y = $d[1]+$d[3]-3; [W]::Move($x,$y); [W]::Down(); foreach ($k in 1..8) { [W]::Move($x-15*$k, $y-5*$k) }; [W]::Up(); Start-Sleep 1
$e = Clock; Say "after resize $e"; Expect ($e[2] -lt $d[2]-60 -and $e[0] -eq $d[0] -and $e[1] -eq $d[1]) 'corner drag resizes and keeps the opposite corner'
# 우클릭 메뉴
[W]::Move($e[0]+60, $e[1]+40); [W]::Right(); Start-Sleep 1; Shot 'menu'; Expect (@(Rects).Count -ge 3) 'context menu opens'
[W]::Keys(0x1B); [W]::Move(40, 600); [W]::Down(); [W]::Up(); Start-Sleep 2
$r = Rects; Say ("after outside click: " + ($r -join ' | ')); Shot 'outside'
Expect (@($r).Count -eq 1) 'clicking elsewhere hides the row and menu'
$left = 0
foreach ($k in 1..12) { [W]::Move($e[0]+60, $e[1]+40); Start-Sleep -Milliseconds 120; [W]::Right(); Start-Sleep -Milliseconds 500; [W]::Keys(0x1B); if ($k % 2) { Start-Sleep -Milliseconds (10 * $k) }; [W]::Move(40, 600); [W]::Down(); [W]::Up(); Start-Sleep -Milliseconds 1600; if (@(Rects).Count -ne 1) { $left++ } }
Expect ($left -eq 0) "nothing stays after closing the menu and leaving, 12 times (left $left)"
# 단축키
[W]::Keys(0x11,0x12,0x53); Start-Sleep 1; $f = Clock; Expect ($f[2] -lt $e[2]) 'Ctrl+Alt+S hides seconds'
[W]::Keys(0x11,0x12,0x54); Start-Sleep 1; Expect (@(Rects).Count -eq 0) 'Ctrl+Alt+T hides the clock'
[W]::Keys(0x11,0x12,0x54); Start-Sleep 1; Expect (@(Rects).Count -eq 1) 'Ctrl+Alt+T shows it again'
# 전체화면
[W]::Keys(0x11,0x12,0x46); Start-Sleep 2; Shot 'fullscreen'; $s = [Windows.Forms.Screen]::PrimaryScreen.Bounds; $g = Clock; Expect ($g[2] -eq $s.Width -and $g[3] -eq $s.Height) 'fullscreen covers the screen'
[W]::Keys(0x11,0xBB); [W]::Keys(0x11,0xBB); [W]::Keys(0x11,0xBB); Start-Sleep 1; Shot 'fullscreen-max'
[W]::Keys(0x1B); Start-Sleep 1; $g = Clock; Expect ($g[2] -lt $s.Width) 'Esc leaves fullscreen'
# 두 번째 실행 → 설정 창
Start-Process $exe; Start-Sleep 3; Shot 'settings'; Expect (@(Rects).Count -ge 2) 'second launch opens settings'
Expect ((Get-Process Tock).Count -eq 1 -or @(Get-Process Tock).Count -eq 1) 'single instance'
# 화면 공유에서 숨기기
Stop-Process $app.Id; Start-Sleep 1; (Get-Content "$cfg\settings.ini") -replace 'hideInScreenShare=0','hideInScreenShare=1' | Set-Content "$cfg\settings.ini" -Encoding ascii
$app = Start-Process $exe -PassThru; Start-Sleep 4; Expect (@(Rects).Count -eq 1) 'running with hide-in-share'; Shot 'hidden'
$app.Refresh(); $t0 = $app.TotalProcessorTime; Start-Sleep 10; $app.Refresh(); Say ("cpu " + [Math]::Round(($app.TotalProcessorTime-$t0).TotalSeconds*10,1) + "%  memory " + [int]($app.WorkingSet64/1MB) + " MB")
Stop-Process $app.Id
# ---- 스톱워치와 LAP 목록 ----
function Ini($k) { Start-Sleep -Milliseconds 700; $l = Get-Content "$cfg\settings.ini" -Encoding utf8 | Where-Object { $_.StartsWith("$k=") }; if ($l) { "$l".Substring($k.Length + 1) } else { '' } }
function All { Rects | ForEach-Object { ,([int[]]($_ -split ',')) } }
function Hot($k) { [W]::Keys(0x11, 0x12, $k); Start-Sleep -Milliseconds 250 }
[W]::Move(40, 600)
"hideInScreenShare=0`nfontSize=50`nappLang=ko`nmode=Stopwatch`nposX=300`nposY=200`npreAlerts=3" | Set-Content "$cfg\settings.ini" -Encoding ascii
Remove-Item "$cfg\crash.log" -ErrorAction SilentlyContinue
$app = Start-Process $exe -PassThru; Start-Sleep 4
Hot 0x47; foreach ($k in 1..9) { Hot 0x45 }; Start-Sleep 1
$r = @(All); Say ("stopwatch: " + ((Rects) -join ' | ')); Expect ($r.Count -eq 2) 'LAP list appears'
$c = @($r | Where-Object { $_[0] -eq 300 -and $_[1] -eq 200 })[0]; $l = @($r | Where-Object { $_[1] -ne 200 })[0]
Expect ($c -and $l -and $l[2] -eq $c[2] -and $l[0] -eq $c[0] -and $l[1] -ge $c[1]+$c[3]+3 -and $l[1] -le $c[1]+$c[3]+8) 'LAP list is under the clock with the same width'
Expect ((Ini 'sw.laps').Split(',').Count -eq 9) 'nine LAPs saved'
Shot 'laps'
[W]::Move($l[0]+60, $l[1]+30); [W]::Wheel(-120); [W]::Wheel(-120); Start-Sleep -Milliseconds 500; Shot 'laps-scrolled'
$t = @(All | Where-Object { $_[3] -lt 60 }); Expect ($t.Count -eq 1 -and $t[0][1] -lt $c[1]) 'hovering the LAP list shows the toolbar'
Set-Clipboard 'x'; [W]::Down(); [W]::Up(); Start-Sleep 1; $clip = @(Get-Clipboard); Say ("copied: " + $clip.Count + " lines, first " + $clip[0]); Expect ($clip.Count -eq 9 -and $clip[0] -match '^LAP 1\t') 'clicking the list copies every LAP'
$app.Refresh(); $t0 = $app.TotalProcessorTime; Start-Sleep 8; $app.Refresh(); Say ("stopwatch cpu " + [Math]::Round(($app.TotalProcessorTime-$t0).TotalSeconds*12.5,1) + "%  memory " + [int]($app.WorkingSet64/1MB) + " MB")
# 화면 맨 위로 옮기면 툴바는 목록 아래로
[W]::Move($c[0]+60, $c[1]+40); [W]::Down(); foreach ($k in 1..10) { [W]::Move($c[0]+60, $c[1]+40-20*$k) }; [W]::Up(); Start-Sleep 1
$r = @(All); Say ("top: " + ((Rects) -join ' | ')); Shot 'laps-top'
$c = @($r | Sort-Object { $_[1] })[0]; $l = @($r | Where-Object { $_[3] -gt 60 -and $_[1] -gt $c[1] })[0]; $t = @($r | Where-Object { $_[3] -lt 60 })[0]
Expect ($l -and $t -and $t[1] -ge $l[1]+$l[3]) 'toolbar goes below the LAP list at the top of the screen'
# 다시 켜도 이어 감
[W]::Move(40, 600); Stop-Process $app.Id; Start-Sleep 1; $app = Start-Process $exe -PassThru; Start-Sleep 4; Expect (@(All).Count -eq 2 -and (Ini 'sw.running') -eq '1') 'stopwatch and LAPs survive a restart'
Hot 0x47; Hot 0x45; Expect (@(All).Count -eq 1 -and (Ini 'sw.laps') -eq '') 'reset clears the list'

# ---- 타이머: 시간 입력 → 미리 알림 → 끝남 → 끄기 ----
Hot 0x4D; Hot 0x4D; Expect ((Ini 'mode') -eq 'Timer') 'Ctrl+Alt+M cycles the mode'
[W]::Move(40, 600); Start-Sleep 1; $c = Clock; [W]::Move($c[0]+60, $c[1]+40); Start-Sleep 1
$t = @(All | Where-Object { $_[3] -lt 60 })[0]; Say ("toolbar $t"); Shot 'timer-idle'
[W]::Move($t[0]+64, $t[1]+15); [W]::Down(); [W]::Up(); Start-Sleep 2; Say ("setup: " + ((Rects) -join ' | ')); Shot 'timer-setup'
Expect (@(All | Where-Object { $_[3] -gt 220 }).Count -eq 1) 'timer setup opens'
[Windows.Forms.SendKeys]::SendWait('0:06{ENTER}'); Start-Sleep 1
Expect (@(All | Where-Object { $_[3] -gt 220 }).Count -eq 0 -and (Ini 'tm.phase') -eq 'Running' -and (Ini 'tm.duration') -eq '6') 'typing a time and Enter starts the timer'
Start-Sleep 1; Shot 'timer-alert'; Start-Sleep 4; Shot 'timer-done'; Expect ((Ini 'tm.phase') -eq 'Finished') 'timer finishes'
$c = Clock; [W]::Move($c[0]+60, $c[1]+40); [W]::Down(); [W]::Up(); [W]::Down(); [W]::Up(); Expect ((Ini 'tm.phase') -eq 'Idle') 'a click stops the alert and a double click does not restart'
# 숨긴 동안 끝나면 다시 보임
[W]::Move(40, 600); Hot 0x47; Hot 0x54; Start-Sleep 1; Expect (@(All).Count -eq 0) 'hidden while running'; Start-Sleep 6; Expect (@(All).Count -ge 1) 'the clock comes back when the timer ends'
Hot 0x45; Expect ((Ini 'tm.phase') -eq 'Idle') 'Ctrl+Alt+E stops the alert'
Hot 0x46; Start-Sleep 1; Shot 'timer-fullscreen'; [W]::Keys(0x1B); Start-Sleep 1
[W]::Move($c[0]+60, $c[1]+40); [W]::Right(); Start-Sleep 1; Shot 'timer-menu'; [W]::Keys(0x1B)
Expect (-not $app.HasExited -and -not (Test-Path "$cfg\crash.log")) 'no crash'
Stop-Process $app.Id

# ---- 일정: 입력 → 목록 → 되돌리기 → 잠금 ----
[W]::Move(40, 600)
"hideInScreenShare=0`nfontSize=60`nappLang=en`nposX=300`nposY=200" | Set-Content "$cfg\settings.ini" -Encoding ascii
Remove-Item "$cfg\crash.log" -ErrorAction SilentlyContinue
$app = Start-Process $exe -PassThru; Start-Sleep 4
$r = @(All); Say ("agenda: " + ((Rects) -join ' | ')); Expect ($r.Count -eq 2) 'the event field is under the clock'
$c = @($r | Where-Object { $_[0] -eq 300 -and $_[1] -eq 200 })[0]; $i = @($r | Where-Object { $_[1] -ne 200 })[0]
Expect ($c -and $i -and $i[2] -eq $c[2] -and $i[0] -eq $c[0] -and $i[1] -ge $c[1]+$c[3]+3 -and $i[1] -le $c[1]+$c[3]+8) 'the field has the width of the clock'
$other = Start-Process notepad -PassThru; Start-Sleep 3; $was = [W]::Front(); Say "front $was app $($app.Id)"
[W]::Move($i[0]+40, $i[1]+[int]($i[3]/2)); [W]::Down(); [W]::Up(); Start-Sleep 1; Shot 'agenda-typing'; $before = [W]::Front(); Expect ($before -eq $app.Id) 'clicking the field gives it the keyboard'
[Windows.Forms.SendKeys]::SendWait('tomorrow 3pm Lunch with Sam'); Start-Sleep 1; Shot 'agenda-typed'; [Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 1
$v = Ini 'agenda.items'; Say "items $v"; Expect ($v -match '^\d+\|\|Lunch with Sam$') 'typing and Enter saves the event'
$now = [W]::Front(); Expect ($now -eq $was -and $now -ne $app.Id) "the keyboard goes back after saving ($now)"; Stop-Process $other.Id -ErrorAction SilentlyContinue; Expect (@(All).Count -ge 2) 'the field stays'; Expect ((Ini 'showAgenda') -eq '1') 'the clock shows the event'; Start-Sleep 3; Shot 'agenda-saved'
$i = @(All | Where-Object { $_[1] -gt 200 -and $_[0] -eq 300 } | Sort-Object { $_[1] })[0]
[W]::Move($i[0]+$i[2]-18, $i[1]+18); [W]::Down(); [W]::Up(); Start-Sleep 1; Shot 'agenda-list'
$o = @(All | Where-Object { $_[1] -gt 200 -and $_[0] -eq 300 } | Sort-Object { $_[1] })[0]; Say "list $o"; Expect ($o[3] -gt $i[3] + 60) 'the arrow opens the list'
# 마지막 줄의 ✕ → 사라짐, 되돌리기 → 돌아옴
$y = $o[1]+$o[3]-18; [W]::Move($o[0]+80, $y); Start-Sleep -Milliseconds 400; Shot 'agenda-hover'; [W]::Move($o[0]+$o[2]-20, $y); [W]::Down(); [W]::Up(); Expect ((Ini 'agenda.items') -eq '') 'the x deletes the event'
Shot 'agenda-undo'; [W]::Move($o[0]+$o[2]-28, $y); [W]::Down(); [W]::Up(); Expect ((Ini 'agenda.items') -match 'Lunch') 'undo brings it back'
# 글을 쓰는 동안 Ctrl +/- 로 글자 크기
[W]::Move($o[0]+40, $o[1]+18); [W]::Down(); [W]::Up(); Start-Sleep 1; [W]::Keys(0x11,0xBB); [W]::Keys(0x11,0xBB); $v = Ini 'agendaScale'; Expect ($v -eq '1.2') "Ctrl + makes the event text bigger ($v)"
$z = @(All | Where-Object { $_[1] -gt 200 } | Sort-Object { $_[2]*$_[3] } -Descending)[0]; Expect ($z[3] -gt $o[3]) 'the list grows with the text'; Shot 'agenda-zoom'
[W]::Keys(0x11,0xBD); $v = Ini 'agendaScale'; Expect ($v -eq '1.1') "Ctrl - makes it smaller ($v)"; [W]::Keys(0x11,0x30); $v = Ini 'agendaScale'; Expect ($v -eq '1') "Ctrl 0 resets ($v)"
[W]::Keys(0x1B); Start-Sleep 1
# 화면 옆으로 던지면 손잡이만 남고, 누르면 나옴
$wa = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea
function Flick($dx) { $q = Clock; [W]::Move($q[0]+70, $q[1]+40); [W]::Down(); [W]::Glide($q[0]+70, $q[1]+40, $dx, 12); [W]::FastUp(); Start-Sleep 1; [W]::Move([int]($wa.Width/2), $wa.Bottom-40); Start-Sleep 1 }
Flick 400; $r = @(All); Say ("flicked: " + ((Rects) -join ' | ')); Shot 'stash'; Expect ($r.Count -eq 1 -and $r[0][2] -lt 60 -and $r[0][0]+$r[0][2] -eq $wa.Right) 'a flick to the right leaves only the tab'
$t = $r[0]; [W]::Move($t[0]+10, $t[1]+20); [W]::Down(); [W]::Up(); Start-Sleep 1; [W]::Move([int]($wa.Width/2), $wa.Bottom-40); Start-Sleep 1; $q = @(All | Where-Object { $_[0]+$_[2] -eq $wa.Right-16 }); Say ("back: " + ((Rects) -join ' | ')); Shot 'stash-back'; Expect ($q.Count -ge 1 -and @(All).Count -ge 2) 'clicking the tab brings the clock back'
Flick -700; $r = @(All); Say ("left: " + ((Rects) -join ' | ')); Expect ($r.Count -eq 1 -and $r[0][0] -eq $wa.Left) 'a flick to the left'
Hot 0x54; Start-Sleep 1; Say ("hotkey: " + ((Rects) -join ' | ')); Expect (@(All).Count -ge 2) 'Ctrl+Alt+T brings it back'
$q = Clock; Expect ([Math]::Abs($q[0] - 16) -le 1) 'it comes back next to the left edge'
# 잠그면 입력란이 사라지고 자물쇠만, 두 번 클릭하면 풀림
[W]::Move(40, 600); Start-Sleep 1; Hot 0x4C; Expect ((Ini 'locked') -eq '1') 'locked'; Say ("locked: " + ((Rects) -join ' | ')); Shot 'locked'
$c = Clock; [W]::Move($c[0]+$c[2]-12, $c[1]+12); [W]::Down(); [W]::Up(); Start-Sleep 1; Expect ((Ini 'locked') -eq '1') 'one click keeps the lock'
[W]::Down(); [W]::Up(); [W]::Down(); [W]::Up(); Expect ((Ini 'locked') -eq '0') 'a double click on the lock unlocks'
Expect (-not $app.HasExited -and -not (Test-Path "$cfg\crash.log")) 'no crash with events'
Stop-Process $app.Id; Start-Sleep 1; $app = Start-Process $exe -PassThru; Start-Sleep 4; Expect ((Ini 'agenda.items') -match 'Lunch') 'events survive a restart'
Stop-Process $app.Id

# ---- 멈춤: 타이머가 도는 동안 탐색기가 답하지 않아도 시계는 계속 가야 함 ----
[W]::Move(40, 600)
"hideInScreenShare=0`nfontSize=50`nappLang=ko`nmode=Timer`nposX=300`nposY=200`npreAlerts=3`ntimerSound=none" | Set-Content "$cfg\settings.ini" -Encoding ascii
Remove-Item "$cfg\stall.log" -ErrorAction SilentlyContinue
$app = Start-Process $exe -ArgumentList '--watchdog' -PassThru; Start-Sleep 4
function Stalls { if (Test-Path "$cfg\stall.log") { Get-Content "$cfg\stall.log" | Select-Object -First 70 | ForEach-Object { Say "  $_" }; Remove-Item "$cfg\stall.log"; $true } else { $false } }
$c = Clock; Hot 0x47; [W]::Move($c[0]+60, $c[1]+40); Start-Sleep 1; $t = @(All | Where-Object { $_[3] -lt 60 })[0]; if ($t) { [W]::Move($t[0]+64, $t[1]+15) }
Start-Sleep 60; Expect (-not (Stalls)) 'a minute of running with the mouse on the toolbar never stalls'
Hot 0x45; $bad = 0
foreach ($k in 1..20) {
  [W]::Move(40, 600); Start-Sleep 1; $c = Clock; [W]::Move($c[0]+60, $c[1]+40); Start-Sleep 1; $t = @(All | Where-Object { $_[3] -lt 60 })[0]
  if (-not $t) { Say "  $k no toolbar"; continue }
  [W]::Move($t[0]+64, $t[1]+15); [W]::Down(); [W]::Up(); Start-Sleep 1; $open = (Rects) -join ' | '; if ($k % 2) { [Windows.Forms.SendKeys]::SendWait('0:04{ENTER}') } else { [W]::Keys(0x30); [W]::Keys(0x10,0xBA); [W]::Keys(0x30); [W]::Keys(0x34); [W]::Keys(0x0D) }; Start-Sleep 2; Shot 'hunt-a'; Start-Sleep 3; Shot 'hunt-b'
  $v = Ini 'tm.phase'; Say "  $k $(if ($k % 2) { 'sendkeys' } else { 'keys' }) phase $v $(Ini 'tm.duration') | $open"; if ($v -ne 'Finished') { $bad++; Say "  $k phase $v | $open"; Copy-Item shots/live-hunt-a.png "shots/live-bad$k-a.png"; Copy-Item shots/live-hunt-b.png "shots/live-bad$k-b.png" }
  if (Stalls) { $bad++; Say "  $k stalled | $open" }
  Hot 0x45
}
Expect ($bad -eq 0) "a timer started from the setup window ends on time, 20 times (bad $bad)"; Hot 0x47
$x = @(Get-Process explorer -ErrorAction SilentlyContinue); Say "explorer $($x.Count)"; foreach ($e in $x) { $z = [W]::Freeze($e.Handle, $true); $e.Refresh(); Say ("  freeze $z " + (($e.Threads | Group-Object WaitReason | ForEach-Object { "$($_.Name)=$($_.Count)" }) -join ' ')) }; Start-Sleep 5; Shot 'explorer-frozen'; foreach ($e in $x) { [void][W]::Freeze($e.Handle, $false) }; Start-Sleep 3
Expect (-not (Stalls)) 'the clock keeps running while Explorer does not answer'
Expect (-not $app.HasExited -and -not (Test-Path "$cfg\crash.log")) 'no crash at the end'
Stop-Process $app.Id
if ($script:n -gt 0) { throw "$($script:n) checks failed" }
