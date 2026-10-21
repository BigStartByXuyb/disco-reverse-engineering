# =====================================================================
#  Stop-Disco.ps1  ——  停 DISCO 离线版，并把兜底用的"事件桩"一起收掉
#
#  ⚠ 顺序要紧：先停软件（用同事的 Stop-Offline.ps1），再收事件桩。
#     反过来的话，软件还在轮询一个已经消失的事件，行为未定义。
# =====================================================================
$ErrorActionPreference = 'Continue'

$ColleagueStop = 'C:\Disco\6000\cver\360\bat\Stop-Offline.ps1'

Write-Output '=== 1) 停 DISCO（同事的 Stop-Offline）==='
if (Test-Path $ColleagueStop) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ColleagueStop
} else {
    Write-Output "  [!] 找不到 $ColleagueStop"
}

Write-Output ''
Write-Output '=== 2) 收掉事件桩（LogCompactStub）==='
$stubs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
         Where-Object { $_.CommandLine -and $_.CommandLine -like '*LogCompactStub*' }
if ($stubs) {
    foreach ($s in $stubs) {
        Write-Output ("  结束 PID=$($s.ProcessId)")
        Stop-Process -Id $s.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 2
} else {
    Write-Output '  （没有在跑的事件桩）'
}

Write-Output ''
Write-Output '=== 3) 复核 ==='
$left = Get-Process -Name Vm,UraLog,Kit6000_offline,OpePane,NTMMM_offline,LogDBDlg_offline -ErrorAction SilentlyContinue
if ($left) {
    Write-Output '  仍有残留：'
    $left | Select-Object Id, ProcessName | Format-Table -AutoSize | Out-String
} else {
    Write-Output '  [OK] 没有 DISCO 相关进程残留'
}
try {
    $e = [System.Threading.EventWaitHandle]::OpenExisting('LogDB.Compact.Finished')
    $sig = $e.WaitOne(0); $e.Dispose()
    Write-Output ("  [!] LogDB.Compact.Finished 仍在场（已置位=$sig）—— 可能还有别的进程持有")
} catch {
    Write-Output '  [OK] LogDB.Compact.Finished 已消失'
}
