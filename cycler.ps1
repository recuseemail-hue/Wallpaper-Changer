# Switches a display's Wallpaper Alive wallpaper to the next Steam Workshop one
# each time a fullscreen or maximized window covers that display.
# Run with -Check to see what it finds without changing anything.
param([switch]$Check)
$ErrorActionPreference = 'Stop'
$App      = ''        # Wallpaper Alive folder; leave empty to find it through Steam
$Fit      = 'cover'   # "Fill + Preserve Ratio"
$Shuffle  = $true     # random order, no repeats until a display has shown them all; $false = fixed order
$Mute     = $true     # keep every wallpaper silent
$HoldSec  = 0.25       # how long a display must stay covered before switching

# Look for Wallpaper Alive in every Steam library
$Steam = "$((Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath)" -replace '/', '\'
if (-not $App -and $Steam) {
    $libs = @($Steam); $vdf = "$Steam\steamapps\libraryfolders.vdf"
    if (Test-Path -LiteralPath $vdf) { $libs += [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value -replace '\\\\', '\' } }
    $App = $libs | ForEach-Object { "$_\steamapps\common\Wallpaper Alive" } | Where-Object { Test-Path -LiteralPath "$_\static_global\.config" } | Select-Object -First 1
}
if (-not $App) {
    $msg = 'Could not find Wallpaper Alive. Install it from Steam, open it once and pick a wallpaper. If it is already installed, set $App at the top of cycler.ps1.'
    if ($Check) { $msg } else { Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show($msg, 'Wallpaper cycler') }
    exit 1
}
$Workshop = "$(Split-Path (Split-Path $App))\workshop\content\2003310"
$Config   = "$App\static_global\.config"
$Stop     = "$PSScriptRoot\stop.flag"
$Log      = "$PSScriptRoot\cycler.log"

if (-not $Check) {
    $isNew = $false
    $mutex = New-Object System.Threading.Mutex($true, 'WallpaperAliveCycler', [ref]$isNew)
    if (-not $isNew) { exit }
    if (Test-Path -LiteralPath $Stop) { Remove-Item -LiteralPath $Stop }
    if ((Test-Path -LiteralPath $Log) -and (Get-Item -LiteralPath $Log).Length -gt 200KB) { Remove-Item -LiteralPath $Log }
}
function Write-Log($m) { "$(Get-Date -Format 's')  $m" | Out-File -LiteralPath $Log -Append -Encoding utf8 }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
// Listens for Ctrl+Alt+F7 (on/off)
public class HotKey : System.Windows.Forms.NativeWindow {
  [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint vk);
  public bool Ok; public int Presses;
  public HotKey() { CreateHandle(new System.Windows.Forms.CreateParams()); Ok = RegisterHotKey(Handle, 1, 0x4003, 0x76); }
  protected override void WndProc(ref System.Windows.Forms.Message m) { if (m.Msg == 0x312) Presses++; base.WndProc(ref m); }
}
// Small on-screen message that never takes focus
public class Notice : System.Windows.Forms.Form {
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override System.Windows.Forms.CreateParams CreateParams { get { var c = base.CreateParams; c.ExStyle |= 0x08000088; return c; } }
}
public static class Cover {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct MI { public int cb; public RECT mon, work; public int flags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dev; }
  delegate bool MonProc(IntPtr m, IntPtr dc, IntPtr r, IntPtr p); delegate bool WinProc(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, MonProc cb, IntPtr p);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfoW(IntPtr m, ref MI mi);
  [DllImport("user32.dll")] static extern bool EnumWindows(WinProc cb, IntPtr p);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int n);
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int n);
  // device name -> is it covered
  public static Dictionary<string, bool> Get() {
    SetThreadDpiAwarenessContext(new IntPtr(-4));
    var mons = new List<MI>(); var res = new Dictionary<string, bool>();
    EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (m, d, r, p) => { var i = new MI(); i.cb = Marshal.SizeOf(typeof(MI)); if (GetMonitorInfoW(m, ref i)) { mons.Add(i); res[i.dev] = false; } return true; }, IntPtr.Zero);
    EnumWindows((h, p) => {
      if (!IsWindowVisible(h) || IsIconic(h)) return true;
      if ((GetWindowLong(h, -20) & (0x20 | 0x80 | 0x08000000)) != 0) return true; // overlays and tool windows
      int cloaked; if (DwmGetWindowAttribute(h, 14, out cloaked, 4) == 0 && cloaked != 0) return true;
      var s = new StringBuilder(64); GetClassName(h, s, 64); var c = s.ToString(); if (c == "Progman" || c == "WorkerW") return true;
      RECT w; if (DwmGetWindowAttribute(h, 9, out w, 16) != 0) return true;
      foreach (var m in mons) if (w.L <= m.work.L + 2 && w.T <= m.work.T + 2 && w.R >= m.work.R - 2 && w.B >= m.work.B - 2) res[m.dev] = true;
      return true; }, IntPtr.Zero);
    return res;
  }
  // Wallpaper Alive (Chromium) identifies a display by this hash of its device name
  public static string Id(string name) { unchecked {
    byte[] d = Encoding.UTF8.GetBytes(name); int len = d.Length, rem = len & 3, i = 0; uint h = (uint)len, t; len >>= 2;
    for (; len > 0; len--) { h += (uint)(d[i] | d[i+1] << 8); t = ((uint)(d[i+2] | d[i+3] << 8) << 11) ^ h; h = (h << 16) ^ t; i += 4; h += h >> 11; }
    if (rem == 3) { h += (uint)(d[i] | d[i+1] << 8); h ^= h << 16; h ^= (uint)((int)(sbyte)d[i+2] << 18); h += h >> 11; }
    else if (rem == 2) { h += (uint)(d[i] | d[i+1] << 8); h ^= h << 11; h += h >> 17; }
    else if (rem == 1) { h += (uint)(int)(sbyte)d[i]; h ^= h << 10; h += h >> 1; }
    h ^= h << 3; h += h >> 5; h ^= h << 4; h += h >> 17; h ^= h << 25; h += h >> 6; return h.ToString(); } }
}
'@

# Re-read every time, so new subscriptions join in and removed ones drop out
# Steam can leave files behind after an unsubscribe, so also check its live subscription list.
# Returns nothing if the list can't be read; then every folder counts.
# skip.txt holds "id:time_subscribed" entries to leave out; subscribing again changes the time, which brings one back.
function Get-SubscribedIds {
    try {
        $v = Get-ChildItem -Path "$Steam\userdata\*\ugc\2003310_subscriptions.vdf" | Sort-Object LastWriteTime | Select-Object -Last 1
        $skip = @(if (Test-Path -LiteralPath "$PSScriptRoot\skip.txt") { Get-Content -LiteralPath "$PSScriptRoot\skip.txt" })
        [regex]::Matches([IO.File]::ReadAllText($v.FullName), '"publishedfileid"\s*"(\d+)"\s*"time_subscribed"\s*"(\d+)"\s*"disabled_locally"\s*"0"') |
            ForEach-Object { if ($skip -notcontains "$($_.Groups[1].Value):$($_.Groups[2].Value)") { $_.Groups[1].Value } }
    } catch {}
}
function Get-Wallpapers {
    $subs = @(Get-SubscribedIds)
    foreach ($dir in Get-ChildItem -LiteralPath $Workshop -Directory | Sort-Object Name) {
        $f = Get-ChildItem -LiteralPath $dir.FullName -File | Where-Object { $_.Name -notlike 'preview.*' -and $_.Extension -match '^\.(mp4|webm|ogg|gif|png|jpe?g|webp|avif|apng|svg)$' } | Select-Object -First 1
        if (-not $f) { continue }
        $title = $dir.Name
        try { $title = (Get-Content -LiteralPath "$($dir.FullName)\info.json" -Raw -Encoding UTF8 | ConvertFrom-Json).title } catch {}
        # vertical\<id>.mp4 is a version framed for a portrait screen (see make-vertical.py)
        $v = "$PSScriptRoot\vertical\$($dir.Name).mp4"
        $tall = if (Test-Path -LiteralPath $v) { ([Uri]$v).AbsoluteUri } else { $null }
        # converted\<id>.mp4 replaces a video in a format Wallpaper Alive can't play
        $k = "$PSScriptRoot\converted\$($dir.Name).mp4"
        $path = if (Test-Path -LiteralPath $k) { $k } else { $f.FullName }
        [pscustomobject]@{ Tall = $tall; Url = ([Uri]$path).AbsoluteUri; Title = $title; Active = ($subs.Count -eq 0 -or $subs -contains $dir.Name) }
    }
}
function Read-Config { [IO.File]::ReadAllText($Config) | ConvertFrom-Json }
function Save-Config($c) { [IO.File]::WriteAllText($Config, ($c | ConvertTo-Json -Depth 6 -Compress), (New-Object Text.UTF8Encoding($false))) }

function Switch-Wallpaper($dev) {
    $id = [Cover]::Id($dev); $cfg = Read-Config; $all = @(Get-Wallpapers)
    if ($all.Count -lt 2) { return }
    $cur = $cfg.wallpapers.$id
    $others = @($cfg.wallpapers.PSObject.Properties | Where-Object { $_.Name -ne $id } | ForEach-Object { $_.Value.file })
    $at = -1; for ($i = 0; $i -lt $all.Count; $i++) { if ($cur -and $cur.file -in $all[$i].Url, $all[$i].Tall) { $at = $i } }
    $next = $null
    if ($Shuffle) {
        if (-not $seen[$dev]) { $seen[$dev] = @{} }
        if ($at -ge 0) { $seen[$dev][$all[$at].Url] = $true }
        $pool = @($all | Where-Object { $_.Active -and -not ($cur -and $cur.file -in $_.Url, $_.Tall) -and $others -notcontains $_.Url -and -not ($_.Tall -and $others -contains $_.Tall) })
        $fresh = @($pool | Where-Object { -not $seen[$dev].ContainsKey($_.Url) })
        if (-not $fresh.Count) { $seen[$dev].Clear(); $fresh = $pool }
        if ($fresh.Count) { $next = $fresh | Get-Random; $seen[$dev][$next.Url] = $true }
    }
    else { for ($k = 1; $k -le $all.Count; $k++) { $c = $all[($at + $k) % $all.Count]; if ($c.Active -and $others -notcontains $c.Url -and -not ($c.Tall -and $others -contains $c.Tall)) { $next = $c; break } } }
    if (-not $next -or ($cur -and $cur.file -in $next.Url, $next.Tall)) { return }
    $screen = [System.Windows.Forms.Screen]::AllScreens | Where-Object { $_.DeviceName -eq $dev }
    $file = if ($next.Tall -and $screen -and $screen.Bounds.Height -gt $screen.Bounds.Width) { $next.Tall } else { $next.Url }
    $vol = if ($cur -and -not $Mute) { $cur.volume } else { 0 }
    $cfg.wallpapers | Add-Member -NotePropertyName $id -NotePropertyValue ([pscustomobject]@{ file = $file; name = $next.Title; fit = $Fit; volume = $vol }) -Force
    foreach ($p in $cfg.wallpapers.PSObject.Properties) { $p.Value.fit = $Fit }
    Save-Config $cfg
    Write-Log "$dev -> $($next.Title)"
    # A second save makes the app re-check its pause state once the new video has loaded
    $script:resave = (Get-Date).AddSeconds(3)
}
function Show-Notice($text) {
    if ($script:notice) { $script:notice.Dispose() }
    $f = New-Object Notice
    $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.ShowInTaskbar = $false; $f.BackColor = [Drawing.Color]::FromArgb(24, 26, 32)
    $a = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $f.Bounds = New-Object Drawing.Rectangle ($a.Right - 340), ($a.Bottom - 84), 320, 64
    $l = New-Object System.Windows.Forms.Label
    $l.Dock = 'Fill'; $l.TextAlign = 'MiddleCenter'; $l.ForeColor = [Drawing.Color]::White; $l.Font = New-Object Drawing.Font 'Segoe UI', 13; $l.Text = $text
    $f.Controls.Add($l); $f.Show()
    $script:notice = $f; $script:noticeEnd = (Get-Date).AddSeconds(1.8)
}

# Picking a wallpaper by hand sets its volume to 100, so put it back to 0
function Set-Silent {
    $cfg = Read-Config; $loud = @($cfg.wallpapers.PSObject.Properties | Where-Object { "$($_.Value.volume)" -ne '0' })
    if ($loud.Count) { foreach ($p in $loud) { $p.Value.volume = 0 }; Save-Config $cfg; Write-Log 'muted' }
}

# Restarts Wallpaper Alive after a crash. Crashes end with a negative exit code;
# Turn Off (0) and Task Manager (1) do not, so those leave it closed.
function Watch-App {
    if ($script:appProc) {
        if (-not $script:appProc.HasExited) { return }
        $code = $script:appProc.ExitCode; $script:appProc = $null
        if ($code -ge 0) { Write-Log "Wallpaper Alive closed normally ($code)"; return }
        $script:restarts = @($script:restarts | Where-Object { $_ -gt (Get-Date).AddMinutes(-10) })
        if ($script:restarts.Count -ge 3) { Write-Log 'Wallpaper Alive crashed again; not restarting (3 times in 10 minutes)'; Show-Notice 'Wallpaper Alive keeps crashing'; return }
        $script:restarts += Get-Date
        Write-Log ('Wallpaper Alive crashed (0x{0:X8}), restarting' -f $code)
        Start-Sleep -Seconds 1
        explorer.exe ("$App\wallpaper_service\WallpaperAlive.exe" -replace '/', '\')
        return
    }
    if (-not (Get-Process WallpaperAlive -ErrorAction SilentlyContinue)) { return }
    $main = Get-CimInstance Win32_Process -Filter "Name='WallpaperAlive.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine -notmatch '--type=|--quit' } | Select-Object -First 1
    if ($main) {
        $q = Get-Process -Id $main.ProcessId -ErrorAction SilentlyContinue
        if ($q) { [void]$q.Handle; $script:appProc = $q }   # holding the handle keeps the exit code readable
    }
}

if ($Check) {
    $found = @(Get-Wallpapers)
    "Wallpaper Alive: $App"
    "Workshop folder: $Workshop"
    "Wallpapers:      $(@($found | Where-Object Active).Count) in rotation, $($found.Count) on disk, $(@($found | Where-Object Tall).Count) with a vertical version"
    $c = [Cover]::Get(); foreach ($d in $c.Keys) { "Display:         $d (id $([Cover]::Id($d)), covered: $($c[$d]))" }
    exit
}
if (-not (Test-Path -LiteralPath "$PSScriptRoot\config-backup.json")) { Copy-Item -LiteralPath $Config -Destination "$PSScriptRoot\config-backup.json" }
$since = @{}; $done = @{}; $on = $true; $resave = $null; $notice = $null; $noticeEnd = $null
$seen = @{}; $appProc = $null; $restarts = @(); $nextWatch = Get-Date
$key = New-Object HotKey
Write-Log "started (hotkey $(if ($key.Ok) { 'ready' } else { 'unavailable' }))"
while (-not (Test-Path -LiteralPath $Stop)) {
    try {
        [System.Windows.Forms.Application]::DoEvents()
        if ($key.Presses -gt 0) {
            if ($key.Presses % 2) { $on = -not $on }
            $key.Presses = 0; $since.Clear(); $done.Clear()
            $word = if ($on) { 'ON' } else { 'OFF' }
            Write-Log "cycling $word"; Show-Notice "Wallpaper cycling: $word"
        }
        if ($notice -and (Get-Date) -ge $noticeEnd) { $notice.Dispose(); $notice = $null }
        if ($resave -and (Get-Date) -ge $resave) { $resave = $null; Save-Config (Read-Config) }
        if ((Get-Date) -ge $nextWatch) { $nextWatch = (Get-Date).AddSeconds(3); Watch-App; if ($Mute) { Set-Silent } }
        $state = if ($on) { [Cover]::Get() } else { @{} }
        foreach ($dev in @($state.Keys)) {
            if (-not $state[$dev]) { $since.Remove($dev); $done.Remove($dev) }
            elseif (-not $since.ContainsKey($dev)) { $since[$dev] = Get-Date }
            elseif (-not $done[$dev] -and ((Get-Date) - $since[$dev]).TotalSeconds -ge $HoldSec) { $done[$dev] = $true; Switch-Wallpaper $dev }
        }
    } catch { Write-Log "error: $_" }
    Start-Sleep -Milliseconds 100
}
Remove-Item -LiteralPath $Stop; Write-Log 'stopped'
