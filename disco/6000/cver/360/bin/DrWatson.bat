ECHO OFF
CLS

rem ====================================================================
rem ドライブ取得
rem ====================================================================
if "%1" == "" GOTO DEFAULT
SET FD_BAT_DRV=%1
GOTO START
:DEFAULT
SET FD_BAT_DRV=B:\
MachineDetect INSTALLDRV
IF ERRORLEVEL 1 SET FD_BAT_DRV=A:\

:START
rem ====================================================================
rem 	ファイルコピー（OSやPCの種類により、ファイルのありかが違います）
rem ====================================================================
ECHO Backing Up Dr.Watson... 

rem ====================================================================
rem 	OS種類を判定
rem ====================================================================
ECHO Check this OS type...
MachineDetect OS_TYPE
IF ERRORLEVEL 3 GOTO WIN7
IF ERRORLEVEL 2 GOTO WIN7
IF ERRORLEVEL 1 GOTO XP
GOTO NT
:WIN7
xcopy /I /D /Y D:\CrashDumps\*.dmp %FD_BAT_DRV%\CrashDumps\.
xcopy /I /D /Y %LOCALAPPDATA%\CrashDumps\*.dmp %FD_BAT_DRV%\CrashDumps\.
GOTO END
:XP
xcopy "C:\Documents and Settings\All Users\Application Data\Microsoft\Dr Watson\drwtsn32.log" %FD_BAT_DRV%
GOTO END

:NT
rem ====================================================================
rem 	PC種別を判定
rem ====================================================================
ECHO Check this PC type...
MachineDetect PC_TYPE
IF ERRORLEVEL 0 GOTO PC_1G
GOTO PC_NOT_1G
:PC_1G
xcopy C:\drwtsn32.log %FD_BAT_DRV%
xcopy C:\drwtsnSv.log %FD_BAT_DRV%
:PC_NOT_1G
xcopy C:\winnt\drwtsn32.log %FD_BAT_DRV%

:END
ECHO Finished...
ECHO ON
