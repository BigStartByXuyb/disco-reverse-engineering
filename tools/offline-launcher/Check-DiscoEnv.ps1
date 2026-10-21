# =====================================================================
#  Check-DiscoEnv.ps1  ——  DISCO 离线版 · 环境预检（每项都带"能不能自动修"）
#
#  设计原则（对着我们实际踩过的坑定的）
#  ------------------------------------------------------------------
#  ① 【一次列全】不早退 —— 缺 5 项就报 5 项，不要修一个报一个
#  ② 【每项标可修性】OK / FIXABLE（能自动修）/ BLOCKED（要人工）/ INFO（只报告）
#  ③ 【ACE 用功能探针】不是看文件在不在 —— 文件在也可能注册不上
#  ④ 【修复后必须复检】修完重新测一遍，不靠"命令退出码是 0"当判据
#
#  用法：
#      powershell -File Check-DiscoEnv.ps1                 # 人看：带表格输出
#      powershell -File Check-DiscoEnv.ps1 -PassThru       # 程序用：返回对象数组
#      powershell -File Check-DiscoEnv.ps1 -AsJson         # JSON
# =====================================================================
param([switch]$PassThru, [switch]$AsJson)

$ErrorActionPreference = 'SilentlyContinue'

$SCRIPT:Items = New-Object System.Collections.ArrayList

# 状态：OK / FIXABLE / BLOCKED / INFO
function Add-Item {
    param(
        [string]$Id, [string]$Name, [string]$State, [string]$Detail,
        [string]$FixKind,        # '' / 'mkdir' / 'winget' / 'stopdisco' / 'stub' / 'aceinstall' / 'manual'
        [string]$FixCommand,     # 给人工看的那一条命令
        [string]$Note            # 代价 / 前提
    )
    [void]$SCRIPT:Items.Add([pscustomobject]@{
        Id = $Id; Name = $Name; State = $State; Detail = $Detail
        FixKind = $FixKind; FixCommand = $FixCommand; Note = $Note
    })
}

# =====================================================================
# P1  安装目录
# =====================================================================
$linkType = $null
try { $linkType = (Get-Item 'C:\Disco' -Force).LinkType } catch {}
if (-not (Test-Path 'C:\Disco')) {
    Add-Item 'P1' '安装目录 C:\Disco' 'BLOCKED' '不存在' 'manual' `
        '把同事的压缩包解压到 C:\ ，得到 C:\Disco\6000\cver\360\... （不要套一层、不要换盘）'
} elseif ($linkType) {
    Add-Item 'P1' '安装目录 C:\Disco' 'BLOCKED' "它是指向别处的 $linkType" 'manual' `
        'cmd /c rmdir C:\Disco   然后把它解压成真实目录'
} elseif (-not (Test-Path 'C:\Disco\6000\cver\360\bin\OpePane.exe')) {
    Add-Item 'P1' '安装目录 C:\Disco' 'BLOCKED' '目录在，但里面不是 DISCO（可能套成了 C:\Disco\Disco）' 'manual' `
        '改成 C:\Disco\6000\cver\360\bin\OpePane.exe 存在的那种层级'
} else {
    Add-Item 'P1' '安装目录 C:\Disco' 'OK' '真实目录，bin 内容齐' '' ''
}

# =====================================================================
# P2  C:\temp
# =====================================================================
if (Test-Path 'C:\temp' -PathType Container) {
    Add-Item 'P2' 'C:\temp' 'OK' '存在' '' ''
} else {
    Add-Item 'P2' 'C:\temp' 'FIXABLE' '不存在（Dmd.dll 的编码数据读取固定用这个目录）' 'mkdir' `
        'New-Item -ItemType Directory -Path C:\temp -Force'
}

# =====================================================================
# P3  x86 VC++ 运行库
# =====================================================================
$vcNeed = @('mfc140.dll','MSVCP140.dll','VCRUNTIME140.dll')
$vcMiss = @($vcNeed | Where-Object { -not (Test-Path (Join-Path 'C:\Windows\SysWOW64' $_)) })
if ($vcMiss.Count -eq 0) {
    Add-Item 'P3' 'x86 VC++ 运行库' 'OK' 'mfc140 / MSVCP140 / VCRUNTIME140 都在 SysWOW64' '' ''
} else {
    Add-Item 'P3' 'x86 VC++ 运行库' 'FIXABLE' ('缺 ' + ($vcMiss -join ', ') + '（64 位机器也必须装 x86 版）') 'winget' `
        'winget install --id Microsoft.VCRedist.2015+.x86 -e --accept-package-agreements --accept-source-agreements'
}

# =====================================================================
# P4  残留 DISCO 进程
# =====================================================================
$procNames = 'Vm','UraLog','Kit6000','Kit6000_offline','OpePane','NTMMM','NTMMM_offline',
             'LogDBDlg','LogDBDlg_offline','LogDBDlg_offline_test','LogDBDlg_dao_test',
             'BldLifePredict','Starter3','dm','MsgmSock','OptionDaemon','DprDaemon','DeviceRead'
$alive = @()
foreach ($n in $procNames) {
    foreach ($p in @(Get-Process -Name $n -ErrorAction SilentlyContinue)) {
        $alive += [pscustomobject]@{ Name = $n; Id = $p.Id; Dir = (Split-Path $p.Path -Parent) }
    }
}
if ($alive.Count -eq 0) {
    Add-Item 'P4' '残留 DISCO 进程' 'OK' '没有 DISCO 相关进程在跑' '' ''
} else {
    $dirs = @($alive | ForEach-Object { $_.Dir } | Sort-Object -Unique)
    $who  = (($alive | ForEach-Object { "$($_.Name)(PID=$($_.Id))" }) -join ', ')
    if ($dirs.Count -gt 1) {
        Add-Item 'P4' '残留 DISCO 进程' 'FIXABLE' ($who + ' —— 且来自不同安装目录：' + ($dirs -join ' | ') + '（会抢同名 VM 同步对象）') 'stopdisco' `
            'Stop-Offline.ps1（会强制结束）'
    } else {
        Add-Item 'P4' '残留 DISCO 进程' 'FIXABLE' $who 'stopdisco' 'Stop-Offline.ps1'
    }
}

# =====================================================================
# P5  残留的同名 VM 同步对象（软件没在跑但对象还在 —— 会让 dm.exe 挂死）
# =====================================================================
$vmObjNames = 'IGEMEQUIP_VM_SHAREDMEM','IGEMEQUIP_VM_SEM_WRITE','IGEMEQUIP_VM_SEM_READ',
              'IGEMEQUIP_VM_SEM_LOCK','DISCO.VM.MAPTOWRITE','DISCO.VM.WAITRETEVENT',
              'DISCO.VM.WRITEMUTEX','DISCO.VM.WRITESTOPMUTEX'
$vmLeft = @()
foreach ($n in $vmObjNames) {
    $ok = $false
    # 事件
    try { $h = [System.Threading.EventWaitHandle]::OpenExisting($n); $h.Dispose(); $ok = $true } catch {}
    # 信号量
    if (-not $ok) { try { $h = [System.Threading.Semaphore]::OpenExisting($n); $h.Dispose(); $ok = $true } catch {} }
    # 互斥体
    if (-not $ok) { try { $h = [System.Threading.Mutex]::OpenExisting($n); $h.Dispose(); $ok = $true } catch {} }
    # 共享内存
    if (-not $ok) { try { $m = [System.IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting($n); $m.Dispose(); $ok = $true } catch {} }
    if ($ok) { $vmLeft += $n }
}
if ($vmLeft.Count -eq 0) {
    Add-Item 'P5' '残留同名 VM 对象' 'OK' '一个都不在' '' ''
} else {
    # 能自动做的只有"把可能持有它的 DISCO 进程收掉"；收不掉就得人工找
    $holderHint = ''
    if ((Get-Process -Name Vm -ErrorAction SilentlyContinue)) { $holderHint = '（Vm.exe 在跑，它通常就是持有者）' }
    Add-Item 'P5' '残留同名 VM 对象' 'FIXABLE' (($vmLeft -join ', ') + $holderHint + ' —— 残留时 dm.exe 会【挂死】而不是报错') 'stopdisco' `
        'Stop-Offline.ps1；若说完还有，用 handle.exe / Process Explorer 找持有者'
}

# =====================================================================
# P6  x86 Access Database Engine —— 功能探针
# =====================================================================
$aceFiles = @()
foreach ($ver in 'OFFICE16','OFFICE15','OFFICE14') {
    foreach ($f in 'ACECORE.DLL','ACEOLEDB.DLL','ACEDAO.DLL') {
        $pp = "C:\Program Files (x86)\Common Files\microsoft shared\$ver\$f"
        if (Test-Path $pp) { $aceFiles += $pp }
    }
}
$aceProbe = 'n/a'
$ps32 = 'C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe'
if (Test-Path $ps32) {
    # 用临时 .ps1 + -File 调用，避免多行字符串经 -Command 传参时被吃掉
    $probeFile = Join-Path $env:TEMP ('disco-ace-probe-{0}.ps1' -f $PID)
    @'
$r = @()
foreach ($p in 'DAO.DBEngine.120','DAO.DBEngine.36') {
    try { $o = New-Object -ComObject $p; [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o); $r += "$p=OK" }
    catch { $r += "$p=FAIL" }
}
$r -join ';'
'@ | Set-Content -LiteralPath $probeFile -Encoding ASCII
    $aceProbe = (& $ps32 -NoProfile -ExecutionPolicy Bypass -File $probeFile 2>&1 | Out-String).Trim()
    Remove-Item -LiteralPath $probeFile -Force -ErrorAction SilentlyContinue
}
$aceOk  = ($aceProbe -match 'DAO\.DBEngine\.120=OK')
$aceF36 = ($aceProbe -match 'DAO\.DBEngine\.36=OK')
$aceInstaller = 'C:\Disco\reverse-engineering\installers\AccessRuntime-x86-zh-cn.exe'

if ($aceOk) {
    Add-Item 'P6' 'x86 Access 数据库引擎 (ACE)' 'OK' "32 位探针实测可用（$aceProbe）—— 日志/历史功能可用" '' ''
} else {
    # 注意：DBEngine.36=OK 只说明老 Jet 在；离线日志库是 .accdb，要的是 ACE。
    $haveInstaller = Test-Path $aceInstaller
    $extra = if ($aceF36) { '（老版 Jet DBEngine.36 可用，但 .accdb 走的是 ACE）' } else { '' }
    Add-Item 'P6' 'x86 Access 数据库引擎 (ACE)' 'FIXABLE' `
        "32 位探针：$aceProbe —— ACE 不可用$extra；本机只有 x64 的 ACE（通常是 x64 Office 带来的）" 'aceinstall' `
        $(if ($haveInstaller) { "（提权）$aceInstaller" } else { '需要 Microsoft 365 Access Runtime x86' }) `
        '⚠ 可能与 x64 Office 共存冲突；装不上会自动退到"事件桩"，代价是日志/历史功能不可用'
}

# =====================================================================
# P7  日志压缩事件
# =====================================================================
$evOk = $false
try { $e = [System.Threading.EventWaitHandle]::OpenExisting('LogDB.Compact.Finished'); $evOk = $e.WaitOne(0); $e.Dispose() } catch {}
if ($evOk) {
    Add-Item 'P7' 'LogDB.Compact.Finished 事件' 'OK' '在场且已置位' '' ''
} elseif ($aceOk) {
    Add-Item 'P7' 'LogDB.Compact.Finished 事件' 'OK' '不在场，但 ACE 可用 —— 会由 LogDBDlg_offline 正常置位' '' ''
} else {
    Add-Item 'P7' 'LogDB.Compact.Finished 事件' 'FIXABLE' '不在场（且没有 ACE 去置位它）⇒ 界面会永久停在 "Now Log File Under Optimization"' 'stub' `
        '自动起事件桩 LogCompactStub.ps1' '代价：日志/历史功能不可用'
}

# =====================================================================
# P8  离线版关键文件
# =====================================================================
$must = @(
    'C:\Disco\6000\cver\360\bin\NTMMM_offline.exe',
    'C:\Disco\6000\cver\360\bin\Kit6000_offline.exe',
    'C:\Disco\6000\cver\360\bin\DevOffline.dll',
    'C:\Disco\6000\cver\360\bin\OpMgrOffline.dll',
    'C:\Disco\6000\cver\360\bat\Start-Offline.ps1',
    'C:\Disco\6000\cver\360\bat\Stop-Offline.ps1',
    'C:\Disco\6000\cver\360\sdf\STARTUP_OFFLINE_TEST.SDF'
)
$miss = @($must | Where-Object { -not (Test-Path $_) })
if ($miss.Count -eq 0) {
    Add-Item 'P8' '离线版关键文件' 'OK' '7 项全在（offline 副本 / DevOffline / OpMgrOffline / 启停脚本 / 测试 SDF）' '' ''
} else {
    Add-Item 'P8' '离线版关键文件' 'BLOCKED' ('缺 ' + (($miss | ForEach-Object { Split-Path $_ -Leaf }) -join ', ')) 'manual' `
        '这份不是完整的离线版，要向同事要完整包'
}

# =====================================================================
# P9  Office 位数（只报告 —— 它决定 P6 的难度）
# =====================================================================
$ofcX64 = Test-Path 'C:\Program Files\Microsoft Office\root\Office16\WINWORD.EXE'
$ofcX86 = Test-Path 'C:\Program Files (x86)\Microsoft Office\root\Office16\WINWORD.EXE'
$ofcDesc = if ($ofcX64 -and $ofcX86) { 'x64 与 x86 都有' } elseif ($ofcX64) { 'x64' } elseif ($ofcX86) { 'x86' } else { '未检测到 Office' }
Add-Item 'P9' '本机 Office 位数' 'INFO' $ofcDesc 'manual' '' `
    $(if ($ofcX64 -and -not $aceOk) { '⚠ x64 Office 会与 x86 Access Runtime 争 C2R —— 这是 P6 装不上的头号嫌疑' } else { '' })

# =====================================================================
# P10 磁盘空间（只报告）
# =====================================================================
$free = [int]((Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'").FreeSpace / 1GB)
Add-Item 'P10' 'C 盘可用空间' 'INFO' ("$free GB") 'manual' '' `
    $(if ($free -lt 10) { '⚠ 偏紧，运行时写日志/数据可能不够' } else { '' })

# =====================================================================
# 输出
# =====================================================================
if ($PassThru) { return $SCRIPT:Items }
if ($AsJson)   { return ($SCRIPT:Items | ConvertTo-Json -Depth 4) }

Write-Output ''
Write-Output '=============== DISCO 离线版 · 环境预检 ==============='
Write-Output ("时间: " + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))
Write-Output ''
$tag = @{ OK = '[ 通过 ]'; FIXABLE = '[可自动修]'; BLOCKED = '[ 阻塞 ]'; INFO = '[ 报告 ]' }
foreach ($i in $SCRIPT:Items) {
    Write-Output ("{0} {1,-28} {2}" -f $tag[$i.State], $i.Name, $i.Detail)
    if ($i.FixCommand) { Write-Output ("             修复> " + $i.FixCommand) }
    if ($i.Note)       { Write-Output ("             注意> " + $i.Note) }
}
Write-Output ''
$nFix = @($SCRIPT:Items | Where-Object State -eq 'FIXABLE').Count
$nBlk = @($SCRIPT:Items | Where-Object State -eq 'BLOCKED').Count
Write-Output ("小计: 通过 {0} · 可自动修 {1} · 阻塞 {2} · 仅报告 {3}" -f `
    @($SCRIPT:Items | Where-Object State -eq 'OK').Count, $nFix, $nBlk, @($SCRIPT:Items | Where-Object State -eq 'INFO').Count)
if ($nBlk -gt 0) { Write-Output '⇒ 有阻塞项，先按上面的"修复>"处理' }
elseif ($nFix -gt 0) { Write-Output '⇒ 可以跑 Start-Disco.ps1，它会自动把这些修掉' }
else { Write-Output '⇒ 环境齐备' }
Write-Output '======================================================'
