# =====================================================================
#  VmRing.ps1  --  读/写 IGEMEQUIP_VM_SHAREDMEM 里的环形缓冲
#
#  为什么要自己写：
#      dm.exe 依赖 DmDll.dll（本副本里缺失）⇒ 灌数据那条路断了。
#      但 VM 的传输层是一个【命名共享内存的环形缓冲】，格式已经被反出来：
#
#          base+0 : int32  readPtr
#          base+4 : int32  writePtr
#          base+8 : 记录数组，每条 0xE8 (232) 字节，共 100 条
#          记录  = 名字[20] + int32 slot + int32 sub + int32 type + 值[200]
#
#      握手（写一条记录）：
#          SEM_WRITE -= 1   （取一个空槽）
#          SEM_LOCK  -= 1   （进临界区）
#          写记录 + writePtr++ （%100）
#          SEM_LOCK  += 1
#          SEM_READ  += 1   （通知有新记录）
#
#  用法：
#      pwsh -NoProfile -File VmRing.ps1 dump [n]
# =====================================================================
param(
    [string]$Action = 'dump',
    [int]$Count = 100
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = 'Stop'

$NAME = 'IGEMEQUIP_VM_SHAREDMEM'
$REC = 0xE8          # 232
$SLOTS = 100
$NAMELEN = 20
$VALLEN = 200

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Ring {
    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Ansi)]
    public static extern IntPtr OpenFileMappingA(uint access, bool inherit, string name);
    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern IntPtr MapViewOfFile(IntPtr h, uint access, uint hi, uint lo, UIntPtr bytes);
    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Ansi)]
    public static extern IntPtr CreateFileMappingA(IntPtr f, IntPtr attr, uint prot, uint hi, uint lo, string name);
    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern IntPtr CreateSemaphoreA(IntPtr attr, int initial, int max, string name);
    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern IntPtr OpenSemaphoreA(uint access, bool inherit, string name);
}
'@

$hMap = [Ring]::OpenFileMappingA(0x0006, $false, $NAME)   # FILE_MAP_READ|WRITE
if ($hMap -eq [IntPtr]::Zero) { $hMap = [Ring]::CreateFileMappingA([IntPtr]::Zero, [IntPtr]::Zero, 0x04, 0, 0x10000, $NAME) }
if ($hMap -eq [IntPtr]::Zero) { throw "打不开 $NAME (err=$([Runtime.InteropServices.Marshal]::GetLastWin32Error()))" }

$view = [Ring]::MapViewOfFile($hMap, 0x0006, 0, 0, [UIntPtr]::Zero)
if ($view -eq [IntPtr]::Zero) { throw "MapViewOfFile 失败 (err=$([Runtime.InteropServices.Marshal]::GetLastWin32Error()))" }

function RdI32([int]$off) { [Runtime.InteropServices.Marshal]::ReadInt32($view, $off) }
function RdBytes([int]$off, [int]$len) {
    $a = New-Object byte[] $len
    [Runtime.InteropServices.Marshal]::Copy([IntPtr]::Add($view, $off), $a, 0, $len)
    return $a
}
function CStr([byte[]]$b) {
    $i = [Array]::IndexOf($b, [byte]0)
    if ($i -lt 0) { $i = $b.Length }
    # 值可能是 Shift-JIS，尽量解
    return [Text.Encoding]::UTF8.GetString($b, 0, $i)
}

function Dump-Ring() {
    $rp = RdI32 0
    $wp = RdI32 4
    Write-Output ("readPtr=$rp  writePtr=$wp   (共 100 槽，记录 0xE8=232 B)")
    Write-Output ''
    $n = [Math]::Min($Count, $SLOTS)
    for ($i = 0; $i -lt $n; $i++) {
        $off = 8 + $i * $REC
        $nameB = RdBytes $off $NAMELEN
        $nameT = CStr $nameB
        $slot = RdI32 ($off + $NAMELEN)
        $sub = RdI32 ($off + $NAMELEN + 4)
        $type = RdI32 ($off + $NAMELEN + 8)
        $valB = RdBytes ($off + $NAMELEN + 12) $VALLEN
        $valT = CStr $valB
        $mark = ''
        if ($i -lt $wp) { $mark = '*' }      # 已写过的槽（粗略）
        if ($nameT -eq '' -and $valT -eq '' -and $slot -eq 0 -and $type -eq 0) { continue }
        Write-Output ("[{0,3}]{1} name='{2}' slot={3} sub={4} type={5} val='{6}'" -f $i, $mark, $nameT, $slot, $sub, $type, $valT)
        # 值的原始前 48 字节，看是不是二进制
        $hex = ($valB[0..31] | ForEach-Object { $_.ToString('X2') }) -join ' '
        Write-Output ("       raw: $hex")
    }
}

switch ($Action) {
    'dump' { Dump-Ring }
    default { Write-Output "未知动作 $Action（只有 dump）" }
}

[Runtime.InteropServices.Marshal]::Release($view) | Out-Null
