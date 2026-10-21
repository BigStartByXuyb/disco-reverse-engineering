# 把 DISCO 离线版的窗口提到最前，并截图
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

Add-Type @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public class FG {
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, IntPtr p);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    public static string T(IntPtr h) { var s = new StringBuilder(1024); GetWindowTextW(h, s, 1024); return s.ToString(); }
}
'@

$names = @('Vm','UraLog','LogDBDlg_offline','Kit6000_offline','OpePane','NTMMM_offline')
$script:targets = @()
[void][FG]::EnumWindows([FG+EnumProc]{
    param($h, $l)
    $pp = 0
    [void][FG]::GetWindowThreadProcessId($h, [ref]$pp)
    $proc = (Get-Process -Id $pp -ErrorAction SilentlyContinue).ProcessName
    if ($names -contains $proc -and [FG]::IsWindowVisible($h) -and [FG]::T($h) -ne '') {
        $script:targets += $h
    }
    return $true
}, [IntPtr]::Zero)

Write-Output ("找到 " + $script:targets.Count + " 个 DISCO 顶层窗口")

foreach ($h in $script:targets) {
    [void][FG]::ShowWindow($h, 9)          # SW_RESTORE
    [void][FG]::BringWindowToTop($h)
    [void][FG]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 250
}

Start-Sleep -Milliseconds 700

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
$b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($b.X, $b.Y, 0, 0, (New-Object System.Drawing.Size $b.Width, $b.Height))
$out = 'C:\Disco\shots\restart_front.png'
$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
Write-Output ("已存 " + $out)
