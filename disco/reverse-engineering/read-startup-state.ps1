param([int]$TargetId=21772)
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class StartupMemory {
 [DllImport("kernel32.dll",SetLastError=true)] public static extern IntPtr OpenProcess(uint a,bool i,int p);
 [DllImport("kernel32.dll",SetLastError=true)] public static extern bool ReadProcessMemory(IntPtr p,IntPtr a,byte[] b,int s,out IntPtr n);
 [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr p);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] public static extern IntPtr OpenEvent(uint a,bool i,string n);
 [DllImport("ntdll.dll")] public static extern int NtQueryEvent(IntPtr h,int c,int[] b,int s,out int r);
}
'@
$proc=Get-Process -Id $TargetId
$base=$proc.MainModule.BaseAddress.ToInt64()
$handle=[StartupMemory]::OpenProcess(0x410,$false,$TargetId)
if($handle -eq [IntPtr]::Zero){throw 'OpenProcess failed'}
function ReadMemory([long]$address,[int]$size) {
 $buffer=New-Object byte[] $size;$read=[IntPtr]::Zero
 if(-not [StartupMemory]::ReadProcessMemory($handle,[IntPtr]$address,$buffer,$size,[ref]$read)){throw ('Read failed at {0:X}' -f $address)}
 return ,$buffer
}
try {
 $app=$base+0x2F3E30
 $appData=ReadMemory $app 0x80
 $dialog=[BitConverter]::ToUInt32($appData,0x20)
 'ImageBase={0:X8}, AppCandidate={1:X8}, MainWindowPointer={2:X8}' -f $base,$app,$dialog
 if($dialog -gt 0x10000){
  $data=ReadMemory $dialog 0x2B0
  foreach($offset in 0x80,0x84,0x8C,0xB0,0xB4,0xB8,0xBC,0x124,0x2A0,0x2A4) {
   $value=[BitConverter]::ToUInt32($data,$offset)
   'Dialog+{0:X3}={1:X8} ({1})' -f $offset,$value
   if($offset -in 0x8C,0xBC -and $value -gt 0x10000){try {$str=ReadMemory $value 180;[Text.Encoding]::ASCII.GetString($str).Split([char]0)[0]}catch{}}
  }
  $worker=[BitConverter]::ToUInt32($data,0x2A4)
  if($worker -gt 0x10000){
   $workerData=ReadMemory $worker 0x170
   foreach($offset in 0x0C,0x14,0x38,0x44,0x48,0x4C,0x138){'Worker+{0:X3}={1:X8}' -f $offset,[BitConverter]::ToUInt32($workerData,$offset)}
   $command=[BitConverter]::ToUInt32($workerData,0x64)
   'Worker={0:X8}, Worker+64 command={1:X8}' -f $worker,$command
   if($command -gt 0x10000){$str=ReadMemory $command 220;[Text.Encoding]::ASCII.GetString($str).Split([char]0)[0]}
  }
 }
 $proc.Threads | Select-Object Id,ThreadState,WaitReason
 foreach($name in 'SHURTCUT.EVENT','STARTUP.EVENT','ThreadsEvent') {
  $eventHandle=[StartupMemory]::OpenEvent(1,$false,$name)
  if($eventHandle -eq [IntPtr]::Zero){'Event '+$name+': unavailable';continue}
  try {$info=New-Object int[] 2;$needed=0;$status=[StartupMemory]::NtQueryEvent($eventHandle,0,$info,8,[ref]$needed);'Event {0}: queryStatus={1}, type={2}, state={3}' -f $name,$status,$info[0],$info[1]}finally{[void][StartupMemory]::CloseHandle($eventHandle)}
 }
} finally {[void][StartupMemory]::CloseHandle($handle)}
