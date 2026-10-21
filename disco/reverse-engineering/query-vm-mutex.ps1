Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class VmMutexQuery {
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] public static extern IntPtr OpenMutex(uint a,bool b,string n);
 [DllImport("ntdll.dll")] public static extern int NtQueryMutant(IntPtr h,int c,IntPtr b,int n,out int r);
 [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
}
'@
foreach($name in 'DISCO.VM.WRITEMUTEX','DISCO.VM.WRITESTOPMUTEX'){
 $h=[VmMutexQuery]::OpenMutex(1,$false,$name)
 if($h -eq [IntPtr]::Zero){Write-Output "$name absent or inaccessible";continue}
 $b=[Runtime.InteropServices.Marshal]::AllocHGlobal(32)
 try{
  $r=0;$s=[VmMutexQuery]::NtQueryMutant($h,1,$b,16,[ref]$r)
  if($s -eq 0){Write-Output ('{0}: ownerPID={1}, ownerTID={2}' -f $name,[Runtime.InteropServices.Marshal]::ReadIntPtr($b).ToInt64(),[Runtime.InteropServices.Marshal]::ReadIntPtr($b,[IntPtr]::Size).ToInt64())}else{Write-Output ('{0}: query status=0x{1:X8}, required={2}' -f $name,$s,$r)}
 }finally{[Runtime.InteropServices.Marshal]::FreeHGlobal($b);[void][VmMutexQuery]::CloseHandle($h)}
}
