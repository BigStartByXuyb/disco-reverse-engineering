param([int[]]$TargetIds)
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class WaitChainRead {
 [DllImport("advapi32.dll",SetLastError=true)] public static extern IntPtr OpenThreadWaitChainSession(uint f,IntPtr c);
 [DllImport("advapi32.dll",SetLastError=true)] public static extern bool GetThreadWaitChain(IntPtr s,IntPtr c,uint f,uint t,ref uint n,IntPtr nodes,out int cycle);
 [DllImport("advapi32.dll")] public static extern void CloseThreadWaitChainSession(IntPtr s);
}
'@
$s=[WaitChainRead]::OpenThreadWaitChainSession(0,[IntPtr]::Zero)
if($s -eq [IntPtr]::Zero){throw 'WCT session failed'}
try{
 foreach($targetId in $TargetIds){
  $p=Get-Process -Id $targetId -ErrorAction SilentlyContinue
  if(-not $p){continue}
  foreach($thread in $p.Threads){
   $nodes=[Runtime.InteropServices.Marshal]::AllocHGlobal(280*16)
   try{
    [uint32]$count=16;$cycle=0
    $ok=[WaitChainRead]::GetThreadWaitChain($s,[IntPtr]::Zero,7,$thread.Id,[ref]$count,$nodes,[ref]$cycle)
    if(-not $ok){'PID={0} TID={1} WCT error={2}' -f $targetId,$thread.Id,[Runtime.InteropServices.Marshal]::GetLastWin32Error();continue}
    'PID={0} Name={1} TID={2} Nodes={3} Cycle={4}' -f $targetId,$p.ProcessName,$thread.Id,$count,$cycle
    for($i=0;$i -lt $count;$i++){
     $node=[IntPtr]::Add($nodes,280*$i)
     $type=[Runtime.InteropServices.Marshal]::ReadInt32($node)
     $status=[Runtime.InteropServices.Marshal]::ReadInt32($node,4)
     if($type -eq 8){'  THREAD status={0} PID={1} TID={2}' -f $status,[Runtime.InteropServices.Marshal]::ReadInt32($node,8),[Runtime.InteropServices.Marshal]::ReadInt32($node,12)}
     else{'  OBJECT type={0} status={1} name={2}' -f $type,$status,[Runtime.InteropServices.Marshal]::PtrToStringUni([IntPtr]::Add($node,8),128).TrimEnd([char]0)}
    }
   }finally{[Runtime.InteropServices.Marshal]::FreeHGlobal($nodes)}
  }
 }
}finally{[WaitChainRead]::CloseThreadWaitChainSession($s)}
