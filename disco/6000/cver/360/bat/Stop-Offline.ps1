param([switch]$CheckOnly)
$ErrorActionPreference='Stop'
$bin=[IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $PSScriptRoot) 'bin'))
$log=Join-Path $PSScriptRoot 'offline-shutdown.log'
# Only these executable names in this installation's bin directory are eligible.
# VM and logging stay alive until their client applications have stopped.
$names=@('NTMMM_offline','NTMMM','OpePane','Kit6000_offline','Kit6000','Starter3','Start3','BldLifePredict','DeviceRead','DprDaemon','OptionDaemon','MsgmSock','dm','LogDBDlg_offline','LogDBDlg_offline_test','LogDBDlg_dao_test','LogDBDlg','UraLog','Vm')
function Note([string]$message){
 $entry=('{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date),$message)
 Write-Host $entry
 if(-not $CheckOnly){Add-Content -LiteralPath $log -Value $entry -Encoding UTF8}
}
function Get-LocalProcesses([string]$name){
 foreach($process in @(Get-Process -Name $name -ErrorAction SilentlyContinue)){
  try{$path=$process.Path}catch{$path=$null}
  if(-not $path){
   $script:unverified=$true
   Note "Cannot verify path: $name PID=$($process.Id); skipped."
   continue
  }
  $expected=Join-Path $bin ($name+'.exe')
  if([string]::Equals([IO.Path]::GetFullPath($path),$expected,[StringComparison]::OrdinalIgnoreCase)){$process}
 }
}
$script:unverified=$false
try{
 Note "Checking DISCO installation: $bin"
 if($CheckOnly){
  foreach($name in $names){foreach($process in @(Get-LocalProcesses $name)){Note "Would stop $name PID=$($process.Id)"}}
  if($script:unverified){exit 1}
  Note 'Check completed; no processes were stopped.'
  exit 0
 }
 # Request normal UI closure first; allow a bounded interval before cleanup.
 foreach($name in 'NTMMM_offline','NTMMM'){
  foreach($process in @(Get-LocalProcesses $name)){
   if($process.MainWindowHandle -ne [IntPtr]::Zero){
    if($process.CloseMainWindow()){
     Note "Requested main window close: $name PID=$($process.Id)"
     [void]$process.WaitForExit(4000)
    }
   }
  }
 }
 foreach($name in $names){
  foreach($process in @(Get-LocalProcesses $name)){
   try{
    # Recheck the current process path immediately before stopping it.
    $current=Get-Process -Id $process.Id -ErrorAction SilentlyContinue
    if(-not $current){continue}
    $expected=Join-Path $bin ($name+'.exe')
    if(-not [string]::Equals($current.Path,$expected,[StringComparison]::OrdinalIgnoreCase)){
     $script:unverified=$true
     Note "Path changed or unavailable: PID=$($process.Id); skipped."
     continue
    }
    Stop-Process -InputObject $current -ErrorAction Stop
    [void]$current.WaitForExit(3000)
    Note "Stopped $name PID=$($process.Id)"
   }catch{
    if(Get-Process -Id $process.Id -ErrorAction SilentlyContinue){Note "Could not stop $name PID=$($process.Id): $($_.Exception.Message)"}
   }
  }
 }
 $remaining=@(foreach($name in $names){Get-LocalProcesses $name})
 if($remaining.Count -gt 0 -or $script:unverified){
  foreach($process in $remaining){Note "Still running: $($process.ProcessName) PID=$($process.Id)"}
  Note 'Cleanup incomplete. Save the log and check process permissions.'
  exit 1
 }
 Note 'Complete: no matching DISCO application processes remain. Windows stays running.'
 exit 0
}catch{
 Write-Host ('Shutdown failed: '+$_.Exception.Message)
 exit 1
}
