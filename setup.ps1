# =====================================================================
#  setup.ps1 —— 把仓库里的 disco\ 目录部署成 C:\Disco
#
#  为什么必须叫 C:\Disco：
#      离线版的配置与部分二进制里写死了绝对路径；换到 D 盘或套成
#      C:\Disco\Disco 都会起不来。
#
#  用法（在仓库根目录）：
#      powershell -NoProfile -ExecutionPolicy Bypass -File setup.ps1
#      powershell ... -File setup.ps1 -Force     # 覆盖已存在的 C:\Disco
# =====================================================================
param([switch]$Force)

$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$Source   = Join-Path $RepoRoot 'disco'
$Target   = 'C:\Disco'

Write-Output '=============== DISCO 离线版 · 部署 ==============='
Write-Output ("源: $Source")
Write-Output ("目标: $Target")

if (-not (Test-Path $Source)) {
    throw "仓库里没有 disco\ 目录 —— 这个仓不完整，重新拉一次。"
}

if (Test-Path $Target) {
    $existing = @(Get-ChildItem $Target -Force -ErrorAction SilentlyContinue)
    if ($existing.Count -gt 0 -and -not $Force) {
        Write-Output ''
        Write-Output "⚠ $Target 已存在且非空，未做任何改动。"
        Write-Output '   要覆盖：加 -Force（会先删掉现有的 C:\Disco）'
        Write-Output '   或者：直接跑 tools\offline-launcher\Start-Disco.ps1 用现有的'
        return
    }
    if ($Force) {
        Write-Output "  -Force：删除现有 $Target …"
        Remove-Item -LiteralPath $Target -Recurse -Force
    }
}

Write-Output '  复制中（约 320 MB / 4200 个文件，几十秒）…'
$rc = robocopy $Source $Target /E /NFL /NDL /NJH /NJS /NP
# robocopy: 0=无变化 1=已复制 2=有额外 3=1+2 7=有错误
if ($LASTEXITCODE -ge 8) { throw "robocopy 失败，退出码 $LASTEXITCODE" }

# C:\temp —— Dmd.dll 的编码数据读取固定用这个目录
if (-not (Test-Path 'C:\temp' -PathType Container)) {
    New-Item -ItemType Directory -Path 'C:\temp' -Force | Out-Null
    Write-Output '  已建 C:\temp'
}

Write-Output ''
Write-Output '=== 部署后检查 ==='
$ok = $true
foreach ($p in @(
    'C:\Disco\6000\cver\360\bin\OpePane.exe',
    'C:\Disco\6000\cver\360\bin\NTMMM_offline.exe',
    'C:\Disco\6000\cver\360\bat\Start-Offline.ps1',
    'C:\Disco\6000\cver\360\bat\Stop-Offline.ps1',
    'C:\Disco\6000\cver\360\sdf\STARTUP_OFFLINE_TEST.SDF',
    'C:\temp'
)) {
    $yes = Test-Path $p
    if (-not $yes) { $ok = $false }
    Write-Output ('  ' + $(if ($yes) { '[OK] ' } else { '[缺] ' }) + $p)
}

if (-not $ok) { throw '部署后检查未通过，见上面缺的项。' }

Write-Output ''
Write-Output '✓ 部署完成。下一步：'
Write-Output '    powershell -NoProfile -ExecutionPolicy Bypass -File tools\offline-launcher\Start-Disco.ps1'
Write-Output ''
Write-Output '  首次运行会先做环境预检（10 项），能自动修的会问你要不要修。'
Write-Output '  注意：若本机装有 x64 Office，x86 Access Runtime 通常装不上，'
Write-Output '        启动器会自动走"事件桩"路线（日志/历史功能不可用，界面正常）。'
