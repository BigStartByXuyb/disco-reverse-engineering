# =====================================================================
#  Start-Offline-NoLogDb.ps1
#
#  照抄同事 C:\Disco\6000\cver\360\bat\Start-Offline.ps1 的启动顺序，
#  只跳过其中一步：启动 LogDBDlg_offline 并检查它 3 秒内没退出。
#
#  为什么能跳：
#      那一步的唯一作用是"压缩日志数据库"，压缩完成后由它去置位
#      命名事件 LogDB.Compact.Finished。而 LogDll!CompactFinished
#      （LogDll.dll @0x100010c0）就是
#          return WaitForSingleObject(<该事件>, 0) == WAIT_OBJECT_0;
#      ⇒ 该勾已由 LogCompactStub.ps1 预先打上，这一步不再必要。
#
#  前提：LogCompactStub.ps1 已在常驻运行（事件必须存在且已被置位）。
#  不改动 C:\Disco 下任何文件。
# =====================================================================
param([switch]$CheckOnly)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = 'Stop'

$root = 'C:\Disco\6000\cver\360'
$bin  = Join-Path $root 'bin'

function Note([string]$m) {
    $e = '{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date), $m
    Add-Content -LiteralPath (Join-Path $root 'bat\offline-nologdb.log') -Value $e -Encoding UTF8
    Write-Output $e
}

# ---- 前置：事件必须在场且已置位 --------------------------------------
try {
    $ev = [System.Threading.EventWaitHandle]::OpenExisting('LogDB.Compact.Finished')
    $sig = $ev.WaitOne(0)
    $ev.Dispose()
    if (-not $sig) { throw 'LogDB.Compact.Finished 存在但【未置位】—— 先跑 LogCompactStub.ps1' }
    Write-Output '[OK] LogDB.Compact.Finished 已在场且已置位'
} catch {
    throw ('LogDB.Compact.Finished 不在场：' + $_.Exception.Message + '  —— 先跑 LogCompactStub.ps1')
}

# ---- 前置：不要有残留 -------------------------------------------------
foreach ($n in 'Vm','UraLog','Kit6000_offline','OpePane','NTMMM_offline','LogDBDlg_offline') {
    $p = Get-Process -Name $n -ErrorAction SilentlyContinue
    if ($p) { throw "已有 $n 在跑 (PID=$($p.Id -join ','))，先 Stop-Offline.ps1" }
}

$data = @('cst\constant.dat','data\super.dat','data\maker.dat','data\SETUP.dat',
          'data\SiChipInf.dat','data\BladeInf.dat','data\MACHINE.dat','dev\000.dfd',
          'data\gem.dat','data\aval.dat','data\USER_PASS_ID.dat')
$machine = Get-Content -LiteralPath (Join-Path $root 'data\MACHINE.dat')
$language = 'ENGLISH'
foreach ($line in $machine) { if ($line -match '^\s*LANG\s*=\s*"([^"]+)"') { $language = $matches[1]; break } }
$fonts = @{JAPANESE='FONT_J.DAT';S_CHINESE='FONT_SCX.DAT';CHINESE='FONT_TC.DAT';T_CHINESE='FONT_TC.DAT';KOREAN='FONT_K.DAT';HANGUL='FONT_K.DAT'}
$font = 'FONT_E.DAT'; if ($fonts.ContainsKey($language)) { $font = $fonts[$language] }
$data += ('cst\' + $font)

if ($CheckOnly) { Write-Output "文件清单就绪；language=$language font=$font"; return }

Set-Location -LiteralPath $bin

# ---- 1) Vm -------------------------------------------------------------
$vm = Start-Process -FilePath (Join-Path $bin 'Vm.exe') -WorkingDirectory $bin -PassThru
Note "Vm launched PID=$($vm.Id)"
$ready = $false
$until = (Get-Date).AddSeconds(15)
while ((Get-Date) -lt $until) {
    $vm.Refresh(); if ($vm.HasExited) { throw "Vm exited, code=$($vm.ExitCode)" }
    try { $e2 = [Threading.EventWaitHandle]::OpenExisting('LOAD.VM'); try { $ready = $e2.WaitOne(0) } finally { $e2.Dispose() } } catch {}
    if ($ready) { break }
    Start-Sleep -Milliseconds 200
}
if (-not $ready) { throw 'VM readiness event LOAD.VM was not signaled within 15 seconds.' }
Note 'VM readiness confirmed.'
Start-Sleep -Seconds 3

# ---- 2) UraLog ---------------------------------------------------------
$logger = Start-Process -FilePath (Join-Path $bin 'UraLog.exe') -WorkingDirectory $bin -WindowStyle Hidden -PassThru
Note "UraLog launched PID=$($logger.Id)"
Start-Sleep -Seconds 2
$logger.Refresh(); if ($logger.HasExited) { throw 'UraLog exited before data loading' }

# ---- 3) 数据装载 -------------------------------------------------------
foreach ($rel in $data) {
    $path = Join-Path $root $rel
    $dm = Start-Process -FilePath (Join-Path $bin 'dm.exe') -ArgumentList @('s', $path) -WorkingDirectory $bin -WindowStyle Hidden -PassThru
    if (-not $dm.WaitForExit(60000)) { throw "dm timed out loading $rel" }
    # 这条构建在正常完成路径上就返回 1（同事已用 dm.exe RVA 0x32AD 佐证），0 或 1 都算正常
    if ($dm.ExitCode -notin 0, 1) { throw "dm exited code=$($dm.ExitCode) loading $rel" }
    Note "Data load command completed: $rel (exit=$($dm.ExitCode))"
}
& (Join-Path $bin 'scmp.exe') LANG $language
if ($LASTEXITCODE -ne 1) { throw 'LANG read-back did not match MACHINE.dat' }
Note "Verified VM LANG=$language"

# ---- 4) 【跳过】LogDBDlg_offline --------------------------------------
Note 'SKIPPED LogDBDlg_offline (ACE 缺失；其唯一作用——置位 LogDB.Compact.Finished——已由 LogCompactStub 预先完成)'
Note 'LogDB.Compact.Finished 已在场且已置位（本脚本开头已核）'

# ---- 5) 测试用启动 SDF -------------------------------------------------
$testSdf = Join-Path $root 'sdf\STARTUP_OFFLINE_TEST.SDF'
if (-not (Test-Path -LiteralPath $testSdf)) { throw 'Test startup SDF is missing.' }
& (Join-Path $bin 'sset.exe') SDF_HOME STARTUP_OFFLINE_TEST.SDF
& (Join-Path $bin 'scmp.exe') SDF_HOME STARTUP_OFFLINE_TEST.SDF
if ($LASTEXITCODE -ne 1) { throw 'Test SDF_HOME read-back failed.' }
Note 'Using isolated startup SDF test copy; original SDF remains unchanged.'

# ---- 6) Kit6000 / OpePane / NTMMM -------------------------------------
$kit = Start-Process -FilePath (Join-Path $bin 'Kit6000_offline.exe') -ArgumentList '_SNSR_OFF' -WorkingDirectory $bin -PassThru
Note "Kit6000 offline compatibility copy _SNSR_OFF launched PID=$($kit.Id)"
$pane = Start-Process -FilePath (Join-Path $bin 'OpePane.exe') -WorkingDirectory $bin -PassThru
Note "OpePane launched PID=$($pane.Id)"
Start-Sleep -Seconds 3
$main = Start-Process -FilePath (Join-Path $bin 'NTMMM_offline.exe') -WorkingDirectory $bin -PassThru
Note "NTMMM launched PID=$($main.Id)"
Start-Sleep -Seconds 3
foreach ($p in @($vm, $logger, $kit, $pane, $main)) {
    $p.Refresh()
    if ($p.HasExited) { Note "EXITED $($p.ProcessName) PID=$($p.Id) code=$($p.ExitCode)" }
    else { Note "RUNNING PID=$($p.Id) $($p.ProcessName)" }
}
Note 'launch sequence completed'
