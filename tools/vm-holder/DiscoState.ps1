# =====================================================================
#  DiscoState.ps1  --  枚举 DISCO 环境里的命名内核对象与进程
#
#  为什么单独写一个：
#     之前那条"信号量没了"的判据是坏的 —— 它用 Semaphore.Release() 去探活，
#     而 Release() 在【满】的信号量上会抛 SemaphoreFullException，
#     被 catch 成"不存在" ⇒ 恒报阴性。
#     正确探法：先 OpenExisting 判"在不在"，再用 WaitOne(0) 逐个取走计数
#     （取得到就是有），最后 Release 原数还回去。
# =====================================================================
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'

function Probe-Semaphore([string]$name, [int]$max = 100) {
    try { $h = [System.Threading.Semaphore]::OpenExisting($name) }
    catch { return @{ exists = $false } }

    $taken = 0
    while ($taken -lt $max -and $h.WaitOne(0)) { $taken++ }
    if ($taken -gt 0) { $h.Release($taken) }
    $h.Dispose()
    return @{ exists = $true; count = $taken; note = "count<=$taken (取到 $taken 个)" }
}

function Probe-Event([string]$name) {
    try { $h = [System.Threading.EventWaitHandle]::OpenExisting($name) }
    catch { return @{ exists = $false } }
    $s = $h.WaitOne(0)
    $h.Dispose()
    return @{ exists = $true; signaled = $s }
}

function Probe-Mapping([string]$name) {
    try { $m = [System.IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting($name); $m.Dispose() }
    catch { return @{ exists = $false } }
    return @{ exists = $true }
}

Write-Output '===== 进程 ====='
Get-Process -Name Starter3, DiskRecognition, LanLinkupCheck, MsgmSock, vm, OpePane, ntmmm, dm, console, MsgmSpy -EA SilentlyContinue |
    Sort-Object ProcessName |
    Format-Table Id, ProcessName, @{n='线程';e={$_.Threads.Count}}, @{n='MB';e={[int]($_.WorkingSet64/1MB)}}, @{n='启动';e={$_.StartTime.ToString('HH:mm:ss')}} -AutoSize | Out-String

Write-Output '===== 命名内核对象 ====='
$objs = @(
    @{ n='IGEMEQUIP_VM_SHAREDMEM'; k='map' }
    @{ n='IGEMEQUIP_VM_SEM_WRITE'; k='sem' }
    @{ n='IGEMEQUIP_VM_SEM_READ';  k='sem' }
    @{ n='IGEMEQUIP_VM_SEM_LOCK';  k='sem' }
    @{ n='DISCO.VM.MAPTOWRITE';    k='evt' }
    @{ n='DISCO.VM.WAITRETEVENT';  k='evt' }
    @{ n='DISCO.VM.WRITEMUTEX';    k='mutex' }
    @{ n='DISCO.VM.WRITESTOPMUTEX';k='mutex' }
    @{ n='Msgm.Sock.Start';        k='evt' }
    @{ n='Msgm.Sock.Ready';        k='evt' }
    @{ n='DISCO.FILEIO.EVENT.NAME';k='evt' }
    @{ n='STARTUP.EVENT';          k='evt' }
    @{ n='SHURTCUT.EVENT';         k='evt' }
    @{ n='ThreadsEvent';           k='evt' }
    @{ n='LOAD.DISK';              k='evt' }
    @{ n='LOAD.VM';                k='evt' }
)
foreach ($o in $objs) {
    switch ($o.k) {
        'sem' {
            $r = Probe-Semaphore $o.n
            if ($r.exists) { Write-Output ('  [有] {0,-26} 计数≈{1}' -f $o.n, $r.count) }
            else { Write-Output ('  [无] {0}' -f $o.n) }
        }
        'evt' {
            $r = Probe-Event $o.n
            if ($r.exists) { Write-Output ('  [有] {0,-26} 已置位={1}' -f $o.n, $r.signaled) }
            else { Write-Output ('  [无] {0}' -f $o.n) }
        }
        'map' {
            $r = Probe-Mapping $o.n
            if ($r.exists) { Write-Output ('  [有] {0,-26} (共享内存)' -f $o.n) }
            else { Write-Output ('  [无] {0}' -f $o.n) }
        }
        'mutex' {
            try { $m = [System.Threading.Mutex]::OpenExisting($o.n); $m.Dispose(); Write-Output ('  [有] {0,-26} (互斥体)' -f $o.n) }
            catch { Write-Output ('  [无] {0}' -f $o.n) }
        }
    }
}

Write-Output '===== 总线 ====='
$t = Get-NetTCPConnection -LocalPort 2121 -EA SilentlyContinue
if ($t) { $t | Select-Object State, LocalAddress, LocalPort, RemoteAddress, RemotePort, OwningProcess | Format-Table -AutoSize | Out-String }
else { Write-Output '  2121 端口无监听' }

Write-Output '===== SH-LAN / 服务 ====='
(Get-NetIPAddress -AddressFamily IPv4 -EA SilentlyContinue | Where-Object { $_.IPAddress -eq '192.168.21.2' } | Measure-Object).Count.ToString() + ' 个 192.168.21.2'
(Get-Service EMG_OMK, EdspDemon_OMK -EA SilentlyContinue | Where-Object Status -eq 'Running' | Measure-Object).Count.ToString() + '/2 个 OMK 服务在跑'
