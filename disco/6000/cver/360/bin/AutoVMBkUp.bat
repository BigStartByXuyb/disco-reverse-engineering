ECHO OFF

cls


SET EXEC_KIND=
SET VM_BKUP_DIR=c:\disco\6000\cver\360\bin
rem SET VM_BKUP_DIR=.

if "%1" == "" goto end
if "%2" == "" goto end
set VM_BKUP_DIR=%1
set MAKE_FOLDER=%2
set EXEC_KIND=%3

c:\disco\6000\cver\360\bin\NSET.exe COMMENT 158

echo %VM_BKUP_DIR%
echo %MAKE_FOLDER%
echo %EXEC_KIND%

rem ŒÃ‚¢ƒtƒHƒ‹ƒ_‚ª5‚ÂˆÈã‚ ‚ê‚Î‚P‚Âíœ
IF NOT EXIST %VM_BKUP_DIR%*%EXEC_KIND% goto backup
for /f "skip=4" %%a in ('dir /b /o-d /ad %VM_BKUP_DIR%*%EXEC_KIND%') do rmdir /S /Q %VM_BKUP_DIR%%%a


:backup

mkdir %VM_BKUP_DIR%%MAKE_FOLDER%
set VFILE=%VM_BKUP_DIR%%MAKE_FOLDER%\VmBackup.txt

echo %VFILE%
date /T > %VFILE%
time /T >> %VFILE%

ECHO\ >> %VFILE%
ECHO S Data: >> %VFILE%
ECHO\ >> %VFILE%
c:\disco\6000\cver\360\bin\sl.exe * >>  %VFILE%

ECHO\ >> %VFILE%
ECHO N Data: >> %VFILE%
ECHO\ >> %VFILE%
c:\disco\6000\cver\360\bin\nl.exe * >>  %VFILE%

ECHO\ >> %VFILE%
ECHO B Data: >> %VFILE%
ECHO\ >> %VFILE%
c:\disco\6000\cver\360\bin\bl.exe * >>  %VFILE%

:Info
set INFOFILE=%VM_BKUP_DIR%%MAKE_FOLDER%\SystemInfo.txt
c:\disco\6000\cver\360\bin\RunDiscoDll.exe MachineInfo.dll PrintSystemInfo %INFOFILE%

:axisInfo
set AXISINFODIR=AxisDebug
xcopy /S /I /C /Y %VM_BKUP_DIR%%AXISINFODIR%  %VM_BKUP_DIR%%MAKE_FOLDER%

:uralog
set URALOGDIR=UraLog
xcopy /S /I /C /Y %VM_BKUP_DIR%%URALOGDIR%  %VM_BKUP_DIR%%MAKE_FOLDER%

:OpeInfo
SET OPE_LOG_DIR=OpeLog
mkdir %VM_BKUP_DIR%%MAKE_FOLDER%\%OPE_LOG_DIR%
xcopy /S /I /C /Y %VM_BKUP_DIR%%OPE_LOG_DIR%  %VM_BKUP_DIR%%MAKE_FOLDER%\%OPE_LOG_DIR%

:BMEM
SET BMEM_DIR=BMEM
mkdir %VM_BKUP_DIR%%MAKE_FOLDER%\%BMEM_DIR%
xcopy /S /I /C /Y %VM_BKUP_DIR%%BMEM_DIR%  %VM_BKUP_DIR%%MAKE_FOLDER%\%BMEM_DIR%

:DecoLog
set DECOINFODIR=DecoLog
rem xcopy /S /I /C /Y %VM_BKUP_DIR%%DECOINFODIR%  %VM_BKUP_DIR%%MAKE_FOLDER%
c:\disco\6000\cver\360\bin\DicerFileCopy.exe /S /I /C /Y /D:TODAY-1 %VM_BKUP_DIR%%DECOINFODIR% %VM_BKUP_DIR%%MAKE_FOLDER%

:SHWatchLog
set SHWATCHINFODIR=SHWatch
rem xcopy /S /I /C /Y %VM_BKUP_DIR%%SHWATCHINFODIR%  %VM_BKUP_DIR%%MAKE_FOLDER%
c:\disco\6000\cver\360\bin\DicerFileCopy.exe /S /I /C /Y /D:TODAY-1 %VM_BKUP_DIR%%SHWATCHINFODIR% %VM_BKUP_DIR%%MAKE_FOLDER%

:KerfcLog
set KERFCLOGDIR=KerfcLog
rem xcopy /S /I /C /Y %VM_BKUP_DIR%%KERFCLOGDIR%  %VM_BKUP_DIR%%MAKE_FOLDER%
c:\disco\6000\cver\360\bin\DicerFileCopy.exe /S /I /C /Y /D:TODAY-1 %VM_BKUP_DIR%%KERFCLOGDIR% %VM_BKUP_DIR%%MAKE_FOLDER%

:DiLog
set DIINFODIR=DiLog
xcopy /S /I /C /Y %VM_BKUP_DIR%%DIINFODIR%  %VM_BKUP_DIR%%MAKE_FOLDER%

:socklog
xcopy c:\disco\6000\cver\360\bin\socklog.txt %VM_BKUP_DIR%

:end
echo Finished.
ECHO ON
