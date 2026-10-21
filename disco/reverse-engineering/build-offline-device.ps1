$ErrorActionPreference='Stop'
$bin='C:\Disco\6000\cver\360\bin'
$bytes=[IO.File]::ReadAllBytes((Join-Path $bin 'Device.dll'))
$pe=[BitConverter]::ToInt32($bytes,60)
$sections=$pe+24+[BitConverter]::ToUInt16($bytes,$pe+20)
$offset=-1
for($i=0;$i -lt [BitConverter]::ToUInt16($bytes,$pe+6);$i++){
 $s=$sections+40*$i
 $rva=[BitConverter]::ToUInt32($bytes,$s+12)
 $size=[BitConverter]::ToUInt32($bytes,$s+16)
 if(0xaf20 -ge $rva -and 0xaf20 -lt $rva+$size){$offset=0xaf20-$rva+[BitConverter]::ToUInt32($bytes,$s+20)}
}
if($offset -lt 0 -or [BitConverter]::ToString($bytes,$offset,6) -ne '0F-85-AA-00-00-00'){throw 'Unexpected Device.dll build'}
# Reuse the existing branch that omits LOAD2 IPU synchronization.
# Keep the DMD reads and their original failure handling below 0xAFD0.
[byte[]]$patch=0xe9,0xab,0,0,0,0x90
[Array]::Copy($patch,0,$bytes,$offset,6)
[IO.File]::WriteAllBytes((Join-Path $bin 'DevOffline.dll'),$bytes)
Get-FileHash (Join-Path $bin 'DevOffline.dll')
