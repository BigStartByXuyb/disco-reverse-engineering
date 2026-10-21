# =====================================================================
#  Shot.ps1  --  列出窗口 / 截图
#
#  为什么不用 PrintWindow：OpePane 的 Key window 走 GDI+/D3D，
#  PrintWindow 抓出来是黑的。所以主用「把窗口摆进屏幕再物理截屏」。
#
#  用法：
#      pwsh -File Shot.ps1 list                  # 列出所有可见顶层窗口
#      pwsh -File Shot.ps1 full  <out.png>       # 全屏截图
#      pwsh -File Shot.ps1 win   <out.png> <标题子串>
#      pwsh -File Shot.ps1 wins  <out.png> <标题子串> [...更多]
#                                        # 把命中的窗口全摆到屏幕内再截
# =====================================================================
param(
    [Parameter(Mandatory = $true)][string]$Action,
    [string]$Out = "$env:TEMP\shot.png",
    [string[]]$Title
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Drawing

Add-Type @'
using System;
using System.Collections.Generic;
using System.Text;
using System.Runtime.InteropServices;
public class W {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr h, EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }

    public static List<IntPtr> Top() {
        var list = new List<IntPtr>();
        EnumWindows((h, l) => { list.Add(h); return true; }, IntPtr.Zero);
        return list;
    }
    public static string Text(IntPtr h) {
        var sb = new StringBuilder(512); GetWindowTextW(h, sb, 512); return sb.ToString();
    }
    public static string Cls(IntPtr h) {
        var sb = new StringBuilder(256); GetClassNameW(h, sb, 256); return sb.ToString();
    }
    public static uint Pid(IntPtr h) { uint p; GetWindowThreadProcessId(h, out p); return p; }
}
'@

function Get-Windows {
    $rows = @()
    foreach ($h in [W]::Top()) {
        $pid_ = [W]::Pid($h)
        $proc = (Get-Process -Id $pid_ -ErrorAction SilentlyContinue).ProcessName
        $r = New-Object W+RECT
        [void][W]::GetWindowRect($h, [ref]$r)
        $rows += [pscustomobject]@{
            Handle  = ('0x{0:X}' -f [int64]$h)
            H       = $h
            Visible = [W]::IsWindowVisible($h)
            Iconic  = [W]::IsIconic($h)
            Proc    = $proc
            Pid     = $pid_
            Class   = [W]::Cls($h)
            Title   = [W]::Text($h)
            Rect    = ('{0},{1} {2}x{3}' -f $r.L, $r.T, ($r.R - $r.L), ($r.B - $r.T))
        }
    }
    return $rows
}

function Save-Screen([string]$path, [int]$x, [int]$y, [int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap $w, $h
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size $w, $h))
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    Write-Output ("[存] $path  ($w x $h)")
}

switch ($Action) {
    'list' {
        Get-Windows | Where-Object { $_.Visible -and $_.Title -ne '' } |
            Sort-Object Proc |
            Format-Table Proc, Pid, Visible, Iconic, Class, Rect, Title -AutoSize | Out-String -Width 220
    }
    'full' {
        $b = [System.Windows.Forms.Screen]::AllScreens
        Add-Type -AssemblyName System.Windows.Forms
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        Save-Screen $Out $b.X $b.Y $b.Width $b.Height
    }
    'win' {
        $hit = Get-Windows | Where-Object { $_.Visible -and $_.Title -like "*$($Title[0])*" } | Select-Object -First 1
        if (-not $hit) { Write-Output "没找到标题含 '$($Title[0])' 的可见窗口"; break }
        $r = New-Object W+RECT; [void][W]::GetWindowRect($hit.H, [ref]$r)
        Write-Output ("命中: $($hit.Proc) [$($hit.Title)] $($hit.Rect)")
        Save-Screen $Out $r.L $r.T ($r.R - $r.L) ($r.B - $r.T)
    }
    'wins' {
        Add-Type -AssemblyName System.Windows.Forms
        $scr = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $hits = @()
        foreach ($t in $Title) {
            $hit = Get-Windows | Where-Object { $_.Visible -and $_.Title -like "*$t*" } | Select-Object -First 1
            if ($hit) { $hits += $hit } else { Write-Output "[未中] $t" }
        }
        # 平铺摆位：从 (0,0) 起，按屏幕宽分行
        $x = 0; $y = 0; $rowH = 0
        foreach ($hit in $hits) {
            $r = New-Object W+RECT; [void][W]::GetWindowRect($hit.H, [ref]$r)
            $w = $r.R - $r.L; $h = $r.B - $r.T
            if ($x + $w -gt $scr.Width) { $x = 0; $y += $rowH + 8; $rowH = 0 }
            [void][W]::ShowWindow($hit.H, 9)      # SW_RESTORE
            [void][W]::SetWindowPos($hit.H, [IntPtr]::Zero, $x, $y, 0, 0, 0x0001 -bor 0x0004)  # NOSIZE|NOZORDER
            [void][W]::SetForegroundWindow($hit.H)
            Write-Output ("摆位: $($hit.Proc) [$($hit.Title)] -> $x,$y  $($w)x$($h)")
            if ($h -gt $rowH) { $rowH = $h }
            $x += $w + 8
        }
        Start-Sleep -Milliseconds 900
        Save-Screen $Out $scr.X $scr.Y $scr.Width $scr.Height
    }
    default { Write-Output "未知动作 $Action（list / full / win / wins）" }
}
