# =====================================================================
#  LogCompactStub.ps1 —— 让 DISCO 那一步"日志文件优化"直接算完成
#
#  背景（实测 + 反汇编取证）
#  -------------------------
#  STARTUP_OFFLINE_TEST.SDF 的最后：
#      @LOOP
#      DLLRTN LogDll CompactFinished, MENU MENUOF.SDF     ← 真就进主菜单
#      @END
#  而 LogDll!CompactFinished 的实现（LogDll.dll @ 0x100010c0）就是：
#      return WaitForSingleObject(<句柄>, 0) == WAIT_OBJECT_0;
#  那个句柄 = 命名事件 "LogDB.Compact.Finished"（字符串就在 LogDll.dll 里）。
#
#  真正去置位它的，是负责压缩日志的 LogDBDlg_offline —— 而它因为缺
#  x86 Access Database Engine（ACE）起不来 ⇒ 事件永远不置位 ⇒ 主菜单进不去。
#
#  本脚本不做别的：把这个命名事件【建出来并置位】，然后一直持有句柄。
#  不修改任何 DISCO 文件、不碰 Office、不需要 Access。
#
#  用法：
#      pwsh -File LogCompactStub.ps1            # 常驻
#      pwsh -File LogCompactStub.ps1 -Check     # 只看事件在不在、置位没有
# =====================================================================
param([switch]$Check)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$NAME = 'LogDB.Compact.Finished'

if ($Check) {
    try {
        $e = [System.Threading.EventWaitHandle]::OpenExisting($NAME)
        $sig = $e.WaitOne(0)
        $e.Dispose()
        Write-Output ("[有] $NAME  已置位=$sig")
    } catch {
        Write-Output ("[无] $NAME")
    }
    return
}

# 手工重置 + 初始已置位：置一次就一直有效，不被 WaitForSingleObject 消耗掉。
# （若 LogDll 自己用作 CreateEvent，同名对象会被复用，仍是这个已置位的对象。）
$createdNew = $false
$ev = [System.Threading.EventWaitHandle]::new($true, [System.Threading.EventResetMode]::ManualReset, $NAME, [ref]$createdNew)

Write-Output ("事件 $NAME")
Write-Output ("  我是创建者吗: $createdNew")
Write-Output ("  当前已置位: " + $ev.WaitOne(0))

# 自证：按名字重新打开一次（走的是和 LogDll 同一条路径）
try {
    $probe = [System.Threading.EventWaitHandle]::OpenExisting($NAME)
    Write-Output ("  按名字重开: 成功，读到已置位=" + $probe.WaitOne(0))
    $probe.Dispose()
} catch {
    Write-Output ("  按名字重开: 失败 —— " + $_.Exception.Message)
}

Write-Output "  (常驻中，Ctrl+C 结束；本进程一退，事件就没了)"
while ($true) { Start-Sleep -Seconds 3600 }
