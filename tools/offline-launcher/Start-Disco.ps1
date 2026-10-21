# =====================================================================
#  Start-Disco.ps1  ——  DISCO 离线版 · 自愈式启动器
#
#  做的事：
#      ① 预检（调 Check-DiscoEnv.ps1 -PassThru）—— 一次列全，不早退
#      ② 有【阻塞】项 → 停下，打印精确的人工修复命令
#      ③ 对【可自动修】的项逐条修，**每修一项都复检**（不拿"命令退出码 0"当判据）
#      ④ 全部复检通过 → 启动
#
#  能自动修的：
#      C:\temp 不存在        → 建目录
#      缺 x86 VC++ 运行库     → winget install（会弹 UAC）
#      有残留进程 / 残留 VM 对象 → 调同事的 Stop-Offline.ps1
#      缺 x86 ACE            → 提权装 AccessRuntime（装不上自动退到事件桩）
#      LogDB 压缩事件没置位   → 起事件桩
#
#  不能自动修的（只报，给命令）：
#      安装目录不对 / 离线版关键文件缺 → 要重新解压或向同事要完整包
#
#  用法：
#      powershell -File Start-Disco.ps1              # 预检+询问+修+启动
#      powershell -File Start-Disco.ps1 -AutoFix     # 不问，直接修
#      powershell -File Start-Disco.ps1 -CheckOnly   # 只看不改
# =====================================================================
param([switch]$AutoFix, [switch]$CheckOnly, [switch]$RetryAce)

$ErrorActionPreference = 'Continue'
$Here   = Split-Path -Parent $MyInvocation.MyCommand.Path
$EnvChk = Join-Path $Here 'Check-DiscoEnv.ps1'
$Stub   = Join-Path $Here 'LogCompactStub.ps1'
$NoLog  = Join-Path $Here 'Start-Offline-NoLogDb.ps1'
$ColleagueStart = 'C:\Disco\6000\cver\360\bat\Start-Offline.ps1'
$ColleagueStop  = 'C:\Disco\6000\cver\360\bat\Stop-Offline.ps1'
$AceInstaller   = 'C:\Disco\reverse-engineering\installers\AccessRuntime-x86-zh-cn.exe'

$TAG = @{ OK = '[ 通过 ]'; FIXABLE = '[可自动修]'; BLOCKED = '[ 阻塞 ]'; INFO = '[ 报告 ]' }

function Show-Items($items) {
    Write-Output ''
    foreach ($i in $items) {
        Write-Output ("{0} {1,-28} {2}" -f $TAG[$i.State], $i.Name, $i.Detail)
        if ($i.FixCommand -and $i.State -ne 'OK') { Write-Output ("             修复> " + $i.FixCommand) }
        if ($i.Note) { Write-Output ("             注意> " + $i.Note) }
    }
    Write-Output ''
}

# ⚠ 必须【同进程】调用：跨 powershell.exe 进程边界，对象会被序列化成字符串，
#    $i.State 就变成空值 ⇒ 后面 Where-Object State 一个都匹配不到 ⇒ 静默地"一项都不修"。
function Get-Items { & $EnvChk -PassThru }

# ---- ① 预检 -----------------------------------------------------------
Write-Output '=============== DISCO 离线版 · 自愈式启动 ==============='
Write-Output '① 环境预检'
$items = @(Get-Items)
Show-Items $items

$blocked = @($items | Where-Object State -eq 'BLOCKED')
$fixable = @($items | Where-Object State -eq 'FIXABLE')

Write-Output ("小计: 可自动修 {0} 项 · 阻塞 {1} 项" -f $fixable.Count, $blocked.Count)

if ($CheckOnly) { Write-Output '（-CheckOnly：只看不改）'; return }

# ---- ② 阻塞 → 停下 ----------------------------------------------------
if ($blocked.Count -gt 0) {
    Write-Output ''
    Write-Output '⇒ 有阻塞项，这些【不能自动修】，先按上面的"修复>"处理：'
    foreach ($b in $blocked) { Write-Output ("   · {0} —— {1}" -f $b.Name, $b.FixCommand) }
    Write-Output ''
    Write-Output '处理完再跑一次本脚本。'
    return
}

# ---- ③ 询问 -----------------------------------------------------------
if ($fixable.Count -eq 0) {
    Write-Output '⇒ 没有需要修的地方，直接启动。'
} else {
    Write-Output ''
    Write-Output ("⇒ 检测到 {0} 项可以自动修：" -f $fixable.Count)
    foreach ($f in $fixable) { Write-Output ("   · {0} —— {1}" -f $f.Name, $f.Detail) }
    if (-not $AutoFix) {
        $ans = Read-Host '现在修吗？[Y/n]'
        if ($ans -and $ans -notmatch '^[Yy]') { Write-Output '已取消。'; return }
    }
}

# ---- ④ 逐项修 + 复检 --------------------------------------------------
function Fix-Mkdir($i) {
    if (-not (Test-Path 'C:\temp')) { New-Item -ItemType Directory -Path 'C:\temp' -Force | Out-Null }
    return (Test-Path 'C:\temp' -PathType Container)
}

function Fix-StopDisco($i) {
    if (-not (Test-Path $ColleagueStop)) { return $false }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ColleagueStop | Out-Null
    Start-Sleep -Seconds 3
    return (@(Get-Process -Name Vm,UraLog,Kit6000_offline,OpePane,NTMMM_offline,LogDBDlg_offline -ErrorAction SilentlyContinue).Count -eq 0)
}

function Fix-Winget($i) {
    Write-Output '    （winget 安装，可能弹 UAC，请点"是"）'
    $cmd = $i.FixCommand
    $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -PassThru `
         -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-Command', $cmd)
    Start-Sleep -Seconds 2
    $miss = @('mfc140.dll','MSVCP140.dll','VCRUNTIME140.dll') | Where-Object { -not (Test-Path (Join-Path 'C:\Windows\SysWOW64' $_)) }
    return ($miss.Count -eq 0)
}

function Test-AceProbe {
    $ps32 = 'C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path $ps32)) { return $false }
    $probeFile = Join-Path $env:TEMP ('disco-ace-probe-{0}.ps1' -f $PID)
    @'
try { $o = New-Object -ComObject DAO.DBEngine.120; [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o); 'OK' } catch { 'FAIL' }
'@ | Set-Content -LiteralPath $probeFile -Encoding ASCII
    $r = (& $ps32 -NoProfile -ExecutionPolicy Bypass -File $probeFile 2>&1 | Out-String).Trim()
    Remove-Item -LiteralPath $probeFile -Force -ErrorAction SilentlyContinue
    return ($r -eq 'OK')
}

function Start-Stub {
    if (-not (Test-Path $Stub)) { return $false }
    Start-Process -FilePath 'powershell.exe' `
        -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File', $Stub) `
        -WindowStyle Hidden | Out-Null
    Start-Sleep -Seconds 3
    try { $e = [System.Threading.EventWaitHandle]::OpenExisting('LogDB.Compact.Finished'); $s = $e.WaitOne(0); $e.Dispose(); return $s } catch { return $false }
}

function Fix-AceInstall($i) {
    if (-not (Test-Path $AceInstaller)) { Write-Output '    （找不到包内的安装器，跳过）'; return $false }

    # 失败记忆：试过一次装不上，就别每次启动都再等一遍（实测会空转 15+ 分钟才退出）
    $marker = Join-Path $env:TEMP 'disco-ace-install-failed.txt'
    if ((Test-Path $marker) -and -not $RetryAce) {
        $when = (Get-Item $marker).LastWriteTime
        if (((Get-Date) - $when).TotalHours -lt 24) {
            Write-Output ("    （{0:MM-dd HH:mm} 试过、没装上；24 小时内不重试。要重试加 -RetryAce）" -f $when)
            return $false
        }
    }

    Write-Output '    （提权安装 x86 Access Runtime，会弹 UAC，请点"是"；最长等 6 分钟）'
    try {
        $proc = Start-Process -FilePath $AceInstaller -Verb RunAs -PassThru -ErrorAction Stop
    } catch {
        Write-Output ('    安装器启动失败：' + $_.Exception.Message)
        Set-Content -LiteralPath $marker -Value ((Get-Date).ToString('s')) -Encoding ASCII
        return $false
    }
    # 这个安装器在这类机器上会"跑起来但什么都不做"，所以必须设超时，不能无限等
    $done = $proc.WaitForExit(360000)
    if (-not $done) {
        Write-Output '    6 分钟没结束（实测它会空转）→ 结束它，判定装不上'
        try { $proc.Kill() } catch {}
        Get-Process -Name 'AccessRuntime-x86-zh-cn','OfficeClickToRun' -ErrorAction SilentlyContinue |
            Where-Object { $_.StartTime -gt (Get-Date).AddMinutes(-10) } |
            ForEach-Object { try { $_.Kill() } catch {} }
    } else {
        Write-Output ("    安装器已退出，码=" + $proc.ExitCode)
    }
    Start-Sleep -Seconds 5
    Write-Output '    复检探针…'
    $ok = Test-AceProbe
    if (-not $ok) { Set-Content -LiteralPath $marker -Value ((Get-Date).ToString('s')) -Encoding ASCII }
    else { Remove-Item -LiteralPath $marker -Force -ErrorAction SilentlyContinue }
    return $ok
}

$results = @()
foreach ($f in $fixable) {
    Write-Output ''
    Write-Output ("修复> {0}" -f $f.Name)
    $ok = $false
    switch ($f.FixKind) {
        'mkdir'      { $ok = Fix-Mkdir $f }
        'stopdisco'  { $ok = Fix-StopDisco $f }
        'winget'     { $ok = Fix-Winget $f }
        'stub'       { $ok = Start-Stub }
        'aceinstall' {
            $ok = Fix-AceInstall $f
            if (-not $ok) {
                Write-Output '    ✗ x86 ACE 装不上（很可能与 x64 Office 共存冲突）'
                Write-Output '    → 退到"事件桩"路线：跳过日志压缩，代价是日志/历史功能不可用'
                $ok = Start-Stub
                if ($ok) { Write-Output '    ✓ 事件桩已置位（日志/历史功能不可用）' }
            } else {
                Write-Output '    ✓ x86 ACE 装上了 —— 走原版流程，日志/历史功能可用'
            }
        }
        default      { $ok = $false }
    }
    Write-Output ("    " + $(if ($ok) { '✓ 复检通过' } else { '✗ 复检未通过' }))
    $results += [pscustomobject]@{ Name = $f.Name; Ok = $ok }
}

# ---- ⑤ 复检全部 -------------------------------------------------------
Write-Output ''
Write-Output '② 修复后复检'
$after = @(Get-Items)
Show-Items $after

# ★ 例外：ACE 这条是"要么装得上、要么永远装不上"。
#   一旦决定走事件桩，它就会永远是 FIXABLE —— 不能让它把启动永远挡住。
#   判据：事件已置位（桩在跑） ⇒ ACE 的缺失已被兜住，降级为"已知代价"，放行。
$evItem  = @($after | Where-Object Id -eq 'P7')
$evOkNow = ($evItem.Count -gt 0 -and $evItem[0].State -eq 'OK')
$leftBlocked = @($after | Where-Object State -eq 'BLOCKED')
$leftFix     = @($after | Where-Object { $_.State -eq 'FIXABLE' -and $_.Id -ne 'P6' })
$aceStill    = @($after | Where-Object { $_.State -eq 'FIXABLE' -and $_.Id -eq 'P6' })

if ($aceStill.Count -gt 0 -and $evOkNow) {
    Write-Output ''
    Write-Output '★ x86 ACE 仍未装上，但事件桩已置位 —— 按"已知代价"放行：'
    Write-Output '   日志/历史数据库不可用（"履歴"这类功能）。'
    Write-Output '   若要补上它：需要在没有 x64 Office 的环境里跑（虚拟机），或换一台机器。'
}

if ($leftBlocked.Count -gt 0 -or $leftFix.Count -gt 0) {
    Write-Output '⇒ 还有项没过，先停在这里，不启动（避免带病启动后又白等一轮）：'
    foreach ($x in ($leftBlocked + $leftFix)) { Write-Output ("   · {0} —— {1}" -f $x.Name, $x.Detail) }
    exit 1
}
if ($aceStill.Count -gt 0 -and -not $evOkNow) {
    Write-Output '⇒ ACE 没装上，事件桩也没起来 —— 两条路都不通，不启动。'
    exit 1
}

# ---- ⑥ 启动 -----------------------------------------------------------
Write-Output '③ 启动'
$aceNow = (Test-AceProbe)
$startRc = 1
if ($aceNow) {
    Write-Output '  x86 ACE 可用 → 走原版流程（Start-Offline.ps1，不做任何兜底）'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ColleagueStart -TestStartupSdf
    $startRc = $LASTEXITCODE
} else {
    Write-Output '  x86 ACE 不可用 → 走事件桩路线（已跳过 LogDBDlg 那一步）'
    Write-Output '  ⚠ 代价：日志/历史数据库不可用（"履歴"这类功能）'
    if (-not (Test-Path $NoLog)) { Write-Output ("  ✗ 缺 " + $NoLog); return }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $NoLog
    $startRc = $LASTEXITCODE
}

Write-Output ''
# 判据是"进程真的起来了"，不是"脚本退出码是 0"—— 两个都看
$running = @(Get-Process -Name Vm,UraLog,Kit6000_offline,OpePane,NTMMM_offline -ErrorAction SilentlyContinue)
if ($startRc -ne 0 -or $running.Count -eq 0) {
    Write-Output ("✗ 启动失败：启动脚本退出码=$startRc，起来的进程数=$($running.Count)")
    Write-Output '  看 C:\Disco\6000\cver\360\bat\offline-startup.log 与 offline-nologdb.log 的最后几行。'
    Write-Output '  常见原因：还有残留进程/对象（跑 Stop-Disco.ps1 再试）。'
    exit 1
}
Write-Output ("✓ 启动完成：$($running.Count) 个进程在跑")
Write-Output '  窗口可能被别的窗口盖住 —— 在任务栏找 "Disco application"。'
Write-Output '  停止用 Stop-Disco.ps1（它会连事件桩一起收掉）。'
