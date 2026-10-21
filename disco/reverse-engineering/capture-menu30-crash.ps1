param([int]$TargetId)
$ErrorActionPreference='Stop'
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class DebugStackRead {
 [DllImport("kernel32.dll",SetLastError=true)] public static extern bool DebugActiveProcess(int p);
 [DllImport("kernel32.dll")] public static extern bool DebugActiveProcessStop(int p);
 [DllImport("kernel32.dll")] public static extern bool DebugSetProcessKillOnExit(bool b);
 [DllImport("kernel32.dll",SetLastError=true)] public static extern bool WaitForDebugEvent(IntPtr b,uint t);
 [DllImport("kernel32.dll")] public static extern bool ContinueDebugEvent(uint p,uint t,uint c);
 [DllImport("kernel32.dll")] public static extern IntPtr OpenThread(uint a,bool i,uint t);
 [DllImport("kernel32.dll",SetLastError=true)] public static extern bool Wow64GetThreadContext(IntPtr t,IntPtr c);
 [DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(uint a,bool i,int p);
 [DllImport("kernel32.dll")] public static extern bool ReadProcessMemory(IntPtr p,IntPtr a,byte[] b,int s,out IntPtr n);
 [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
}
'@
if(-not [DebugStackRead]::DebugActiveProcess($TargetId)){throw ('Attach failed: '+[Runtime.InteropServices.Marshal]::GetLastWin32Error())}
[void][DebugStackRead]::DebugSetProcessKillOnExit($false)
$buffer=[Runtime.InteropServices.Marshal]::AllocHGlobal(256)
$hp=[DebugStackRead]::OpenProcess(0x410,$false,$TargetId)
try{
 $stopAt=(Get-Date).AddSeconds(180)
 while((Get-Date) -lt $stopAt){
  if(-not [DebugStackRead]::WaitForDebugEvent($buffer,1000)){continue}
  $kind=[Runtime.InteropServices.Marshal]::ReadInt32($buffer)
  $eventPid=[uint32][Runtime.InteropServices.Marshal]::ReadInt32($buffer,4)
  $eventTid=[uint32][Runtime.InteropServices.Marshal]::ReadInt32($buffer,8)
  $code=[Runtime.InteropServices.Marshal]::ReadInt32($buffer,16)
  $capture=($kind -eq 1 -and $code -in -1073740791,-1073741819,-1073740777)
  if($kind -eq 1){ "EXCEPTION code={0:X8} TID={1} firstChance={2}" -f $code,$eventTid,[Runtime.InteropServices.Marshal]::ReadInt32($buffer,168) }
  if($capture){
   $p=Get-Process -Id $TargetId
   $modules=@($p.Modules)
   function ModuleAt([long]$address){foreach($m in $modules){$b=$m.BaseAddress.ToInt64();if($address -ge $b -and $address -lt $b+$m.ModuleMemorySize){return ('{0}+0x{1:X}' -f $m.ModuleName,($address-$b))}};return ''}
   foreach($thread in $p.Threads){
    $ht=[DebugStackRead]::OpenThread(0x48,$false,$thread.Id)
    if($ht -eq [IntPtr]::Zero){continue}
    $ctx=[Runtime.InteropServices.Marshal]::AllocHGlobal(716)
    try{
     [Runtime.InteropServices.Marshal]::WriteInt32($ctx,0x10001)
     if(-not [DebugStackRead]::Wow64GetThreadContext($ht,$ctx)){continue}
     $ip=[uint32][Runtime.InteropServices.Marshal]::ReadInt32($ctx,184)
     $sp=[uint32][Runtime.InteropServices.Marshal]::ReadInt32($ctx,196)
     'TID={0} EIP={1:X8} ({2}) ESP={3:X8}' -f $thread.Id,$ip,(ModuleAt $ip),$sp
     $bytes=New-Object byte[] 4096;$read=[IntPtr]::Zero
     if([DebugStackRead]::ReadProcessMemory($hp,[IntPtr][long]$sp,$bytes,4096,[ref]$read)){
      foreach($match in [regex]::Matches([Text.Encoding]::ASCII.GetString($bytes),'[\x20-\x7E]{6,}')){if($match.Value -match 'VERINF|RTEXCHK|TransVib|COMMON|COVER|SH |SYOKI|STARTUP|SDF|DriveInit'){'  STACK TEXT: '+$match.Value}}
      $dumpPath="C:\Disco\reverse-engineering\menu30-stack-$($thread.Id).bin"; [IO.File]::WriteAllBytes($dumpPath,$bytes)
      for($j=0;$j -lt 1024;$j+=4){$ptr=[BitConverter]::ToUInt32($bytes,$j);if($ptr -gt 0x10000 -and $ptr -lt 0x7ffe0000){$tmp=New-Object byte[] 256;$n=[IntPtr]::Zero;if([DebugStackRead]::ReadProcessMemory($hp,[IntPtr][long]$ptr,$tmp,256,[ref]$n)){$txt=[Text.Encoding]::ASCII.GetString($tmp).Split([char]0)[0];if($txt -match "^[\x20-\x7e]{4,}$"){"  PTR SP+{0:X3}={1:X8}: {2}" -f $j,$ptr,$txt}}}}
      $found=0
      for($i=0;$i -lt 4096;$i+=4){$v=[BitConverter]::ToUInt32($bytes,$i);$label=ModuleAt $v;if($label){'  SP+{0:X3}: {1:X8} {2}' -f $i,$v,$label;$found++;if($found -ge 22){break}}}
     }
    }finally{[Runtime.InteropServices.Marshal]::FreeHGlobal($ctx);[void][DebugStackRead]::CloseHandle($ht)}
   }
  }
  $continueStatus=[uint32]0x10002
  if($kind -eq 1 -and -not $capture){$continueStatus=if($code -eq -2147483645){[uint32]0x10002}else{[uint32]0x80010001L}}
  [void][DebugStackRead]::ContinueDebugEvent($eventPid,$eventTid,$continueStatus)
  if($capture -or $kind -eq 5){break}
 }
}finally{[void][DebugStackRead]::DebugActiveProcessStop($TargetId);[void][DebugStackRead]::CloseHandle($hp);[Runtime.InteropServices.Marshal]::FreeHGlobal($buffer)}


