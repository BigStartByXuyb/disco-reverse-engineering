param([switch]$CheckOnly,[switch]$TestStartupSdf)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$bin=Join-Path $root 'bin'
$log=Join-Path $PSScriptRoot 'offline-startup.log'
function Note([string]$message){$entry=('{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date),$message);Add-Content -LiteralPath $log -Value $entry -Encoding UTF8;Write-Output $entry}
$data=@('cst\constant.dat','data\super.dat','data\maker.dat','data\SETUP.dat','data\SiChipInf.dat','data\BladeInf.dat','data\MACHINE.dat','dev\000.dfd','data\gem.dat','data\aval.dat','data\USER_PASS_ID.dat')
$machine=Get-Content -LiteralPath (Join-Path $root 'data\MACHINE.dat')
$language='ENGLISH'
foreach($line in $machine){if($line -match '^\s*LANG\s*=\s*"([^"]+)"'){$language=$matches[1];break}}
$fonts=@{JAPANESE='FONT_J.DAT';S_CHINESE='FONT_SCX.DAT';CHINESE='FONT_TC.DAT';T_CHINESE='FONT_TC.DAT';KOREAN='FONT_K.DAT';HANGUL='FONT_K.DAT'}
$font='FONT_E.DAT';if($fonts.ContainsKey($language)){$font=$fonts[$language]}
$data+=('cst\'+$font)
foreach($path in ($data+@('bin\Vm.exe','bin\dm.exe','bin\UraLog.exe','bin\LogDBDlg_offline.exe','bin\Kit6000_offline.exe','bin\OpMgrOffline.dll','bin\DevOffline.dll','sdf\MENUOF.SDF','sdf\AUTO_VIEW.SDF','sdf\MAN_VIEW.SDF','bin\OpePane.exe','bin\NTMMM_offline.exe'))){if(-not(Test-Path -LiteralPath (Join-Path $root $path))){throw "Missing file: $path"}}
foreach($i in 1..14){$preview=Join-Path $root ('sdf\MV{0:D2}.SDF' -f $i);if(-not(Test-Path -LiteralPath $preview)){throw ("Missing offline manual preview: $preview")}}
foreach($bladeFile in 'BLADEOF.SDF','BV02.SDF','BV03.SDF','BV05.SDF','BV08.SDF','BR04.SDF','BR07.SDF','BV440.SDF','BV44FLT.SDF'){if(-not(Test-Path -LiteralPath (Join-Path $root ('sdf\'+$bladeFile)))){throw ("Missing offline blade page: $bladeFile")}}
foreach($operatorFile in 'OPEROFS.SDF','OV52.SDF','OV55.SDF'){if(-not(Test-Path -LiteralPath (Join-Path $root ('sdf\'+$operatorFile)))){throw ("Missing offline operator page: $operatorFile")}}
$equipmentManifest=Join-Path $root 'sdf\equipment-offline-files.txt'
if(-not(Test-Path -LiteralPath $equipmentManifest)){throw 'Missing equipment offline page manifest'}
foreach($equipmentFile in Get-Content -LiteralPath $equipmentManifest){if(-not(Test-Path -LiteralPath (Join-Path $root ('sdf\'+$equipmentFile)))){throw "Missing offline equipment page: $equipmentFile"}}
$engineeringManifest=Join-Path $root 'sdf\engineering-offline-files.txt'
if(-not(Test-Path -LiteralPath $engineeringManifest)){throw 'Missing engineering offline page manifest'}
foreach($engineeringFile in Get-Content -LiteralPath $engineeringManifest){if(-not(Test-Path -LiteralPath (Join-Path $root ('sdf\'+$engineeringFile)))){throw "Missing offline engineering page: $engineeringFile"}}
if($CheckOnly){Write-Output "Validated files; language=$language; font=$font";return}
if(-not(Test-Path -LiteralPath 'C:\temp' -PathType Container)){throw 'Dmd.dll requires C:\temp for encoded data. Create this directory before starting; original data files must not be replaced.'}
foreach($name in 'Vm','Kit6000','Kit6000_offline','OpePane','NTMMM','NTMMM_offline'){if(Get-Process -Name $name -ErrorAction SilentlyContinue){throw "$name already running. Close the existing software before starting a second instance."}}
$logHelperNames=@('UraLog','LogDBDlg','LogDBDlg_offline','LogDBDlg_offline_test','LogDBDlg_dao_test')
foreach($name in 'BldLifePredict','Starter3','dm','MsgmSock','OptionDaemon','DprDaemon','DeviceRead','UraLog','LogDBDlg','LogDBDlg_offline','LogDBDlg_offline_test','LogDBDlg_dao_test'){
 foreach($existing in @(Get-Process -Name $name -ErrorAction SilentlyContinue)){
  if($logHelperNames -contains $name){
   Note "Closing leftover log window $name PID=$($existing.Id)"
   try{Stop-Process -Id $existing.Id -Force -ErrorAction Stop}
   catch{throw "Failed to close leftover log window $name PID=$($existing.Id): $($_.Exception.Message)"}
  }else{
   throw "Existing DISCO-related process $name PID=$($existing.Id) path=$($existing.Path). Close the other instance first; shared VM synchronization names may conflict."
  }
 }
}
Note 'Starting offline UI directly; Starter3 EmbeddedOS/RAS initialization is not invoked.'
Set-Location -LiteralPath $bin
$vm=Start-Process -FilePath (Join-Path $bin 'Vm.exe') -WorkingDirectory $bin -PassThru
Note "Vm launched PID=$($vm.Id)"
$ready=$false
$until=(Get-Date).AddSeconds(15)
while((Get-Date) -lt $until){
 $vm.Refresh();if($vm.HasExited){throw "Vm exited, code=$($vm.ExitCode)"}
 try{$event=[Threading.EventWaitHandle]::OpenExisting('LOAD.VM');try{$ready=$event.WaitOne(0)}finally{$event.Dispose()}}catch [Threading.WaitHandleCannotBeOpenedException]{}
 if($ready){break};Start-Sleep -Milliseconds 200
}
if(-not $ready){throw 'VM readiness event LOAD.VM was not signaled within 15 seconds. No UI processes were started.'}
Note 'VM readiness confirmed.'
Start-Sleep -Seconds 3
Note 'VM initialization grace period completed.'
$logger=Start-Process -FilePath (Join-Path $bin 'UraLog.exe') -WorkingDirectory $bin -WindowStyle Hidden -PassThru
Note "UraLog DMD_LOG receiver launched PID=$($logger.Id)"
Start-Sleep -Seconds 2
$logger.Refresh();if($logger.HasExited){throw 'UraLog exited before data loading; no data loading was attempted.'}
foreach($relative in $data){
 $path=Join-Path $root $relative
 $dm=Start-Process -FilePath (Join-Path $bin 'dm.exe') -ArgumentList @('s',$path) -WorkingDirectory $bin -WindowStyle Hidden -PassThru
 if(-not $dm.WaitForExit(60000)){throw "dm timed out loading $relative (PID=$($dm.Id)); stopped launching further processes."}
 # This build returns 1 on its normal completion path (dm.exe RVA 0x32AD).
 # The code is not a complete guarantee of data validity; verify key VM values below.
 if($dm.ExitCode -notin 0,1){throw "dm exited code=$($dm.ExitCode) loading $relative"}
 Note "Data load command completed: $relative (exit=$($dm.ExitCode))"
}
& (Join-Path $bin 'scmp.exe') LANG $language
if($LASTEXITCODE -ne 1){throw 'LANG read-back did not match MACHINE.dat; stopped before UI launch.'}
Note "Verified VM LANG=$language"
$logdb=Start-Process -FilePath (Join-Path $bin 'LogDBDlg_offline.exe') -WorkingDirectory $bin -WindowStyle Hidden -PassThru
Note "Offline log database launched PID=$($logdb.Id)"
Start-Sleep -Seconds 3
$logdb.Refresh();if($logdb.HasExited){throw "Offline log database exited code=$($logdb.ExitCode); UI launch stopped."}
if($TestStartupSdf){
 $testSdf=Join-Path $root 'sdf\STARTUP_OFFLINE_TEST.SDF'
 if(-not(Test-Path -LiteralPath $testSdf)){throw 'Test startup SDF is missing.'}
 & (Join-Path $bin 'sset.exe') SDF_HOME STARTUP_OFFLINE_TEST.SDF
 & (Join-Path $bin 'scmp.exe') SDF_HOME STARTUP_OFFLINE_TEST.SDF
 if($LASTEXITCODE -ne 1){throw 'Test SDF_HOME read-back failed.'}
 Note 'Using isolated startup SDF test copy; original SDF remains unchanged.'
}
$kit=Start-Process -FilePath (Join-Path $bin 'Kit6000_offline.exe') -ArgumentList '_SNSR_OFF' -WorkingDirectory $bin -PassThru
Note "Kit6000 offline compatibility copy _SNSR_OFF launched PID=$($kit.Id)"
$pane=Start-Process -FilePath (Join-Path $bin 'OpePane.exe') -WorkingDirectory $bin -PassThru
Note "OpePane launched PID=$($pane.Id)"
Start-Sleep -Seconds 3
$main=Start-Process -FilePath (Join-Path $bin 'NTMMM_offline.exe') -WorkingDirectory $bin -PassThru
Note "NTMMM launched PID=$($main.Id)"
Start-Sleep -Seconds 3
foreach($p in @($vm,$logger,$logdb,$kit,$pane,$main)){$p.Refresh();if($p.HasExited){Note "EXITED $($p.ProcessName) PID=$($p.Id) code=$($p.ExitCode)"}else{Note "RUNNING PID=$($p.Id) title=$($p.MainWindowTitle)"}}
Note 'Process launch sequence completed; inspect application windows for runtime errors.'







