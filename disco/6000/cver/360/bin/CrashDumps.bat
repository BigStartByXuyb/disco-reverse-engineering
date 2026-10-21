ECHO OFF

cls

ECHO Check this OS type...
MachineDetect OS_TYPE
IF ERRORLEVEL 3 GOTO WIN7
IF ERRORLEVEL 2 GOTO WIN7
IF ERRORLEVEL 1 GOTO END
GOTO END
:WIN7

SET CRASHDUPMSDIR=D:\CrashDumps

xcopy /I /D /Y %LOCALAPPDATA%\CrashDumps\*.dmp %CRASHDUPMSDIR%\.

rem ・最新の20ファイル以外を消す
for /f "skip=20" %%a in ('dir %CRASHDUPMSDIR%\*.dmp /b /o:-d') do del %CRASHDUPMSDIR%\%%a

:END

echo Finished.
ECHO ON
