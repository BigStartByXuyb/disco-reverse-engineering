ECHO OFF

cls

if "%1" == "" goto default
set FD_BAT_DRV=%1
goto start_vm
:default
SET FD_BAT_DRV=B:\
MachineDetect INSTALLDRV
IF ERRORLEVEL 1 SET FD_BAT_DRV=A:\

:start_vm
if "%2" == "" goto vm_default
set VM_BKUP_BASE_DIR=%2
goto start
:vm_default
set VM_BKUP_BASE_DIR=d:

:start
echo Backing Up Data.. 
date /T > %FD_BAT_DRV%\VmBackup.txt
time /T >> %FD_BAT_DRV%\VmBackup.txt

echo S Value Writing 
ECHO\ >> %FD_BAT_DRV%\VmBackup.txt
ECHO S Data: >> %FD_BAT_DRV%\VmBackup.txt
ECHO\ >> %FD_BAT_DRV%\VmBackup.txt
c:\disco\6000\cver\360\bin\sl.exe * >>  %FD_BAT_DRV%\VmBackup.txt

echo N Value Writing
ECHO\ >> %FD_BAT_DRV%\VmBackup.txt
ECHO N Data: >> %FD_BAT_DRV%\VmBackup.txt
ECHO\ >> %FD_BAT_DRV%\VmBackup.txt
c:\disco\6000\cver\360\bin\nl.exe * >>  %FD_BAT_DRV%\VmBackup.txt

echo B Value Writing
ECHO\ >> %FD_BAT_DRV%\VmBackup.txt
ECHO B Data: >> %FD_BAT_DRV%\VmBackup.txt
ECHO\ >> %FD_BAT_DRV%\VmBackup.txt
c:\disco\6000\cver\360\bin\bl.exe * >>  %FD_BAT_DRV%\VmBackup.txt


MachineDetect OS_TYPE
if %ERRORLEVEL% == 0 goto end
if %ERRORLEVEL% == 9 goto end
if %ERRORLEVEL% == 99 goto end

:MORECOPY
set COPYCMD=/y
@xcopy c:\disco\6000\cver\360\bin\socklog.txt %FD_BAT_DRV%
@xcopy c:\temp\slog.txt %FD_BAT_DRV%

:BMEM
SET BMEM_DIR=C:\TEMP
@xcopy %BMEM_DIR%\BMEM_* %FD_BAT_DRV%

set VM_BKUP_DIR=%VM_BKUP_BASE_DIR%\VmBackup\
IF NOT EXIST %VM_BKUP_DIR% goto end
@xcopy /s %VM_BKUP_DIR%* %FD_BAT_DRV%\VmBackup\

:end

echo Finished.
ECHO ON
