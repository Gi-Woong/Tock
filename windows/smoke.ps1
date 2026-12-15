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
  public static void Move(int x,int y){ SetCursorPos(x,y); mouse_event(1,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60);}
  public static void Down(){ mouse_event(2,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60);} public static void Up(){ mouse_event(4,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60);}
  public static void Right(){ mouse_event(8,0,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60); mouse_event(16,0,0,0,IntPtr.Zero);}
  public static void Keys(params byte[] k){ foreach(var x in k) keybd_event(x,0,0,IntPtr.Zero); System.Threading.Thread.Sleep(60); for(int i=k.Length-1;i>=0;i--) keybd_event(k[i],0,2,IntPtr.Zero);}
}
'@
New-Item shots -ItemType Directory -Force | Out-Null
$exe = (Resolve-Path out/Tock.exe).Path
$cfg = "$env:APPDATA\Tock"; New-Item $cfg -ItemType Directory -Force | Out-Null
"hideInScreenShare=0`nshowDate=1`nfontSize=70`nappLang=ko`ndateLang=en" | Set-Content "$cfg\settings.ini" -Encoding ascii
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
if ($script:n -gt 0) { throw "$($script:n) checks failed" }
