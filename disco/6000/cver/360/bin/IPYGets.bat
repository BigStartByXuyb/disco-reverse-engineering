echo off
cls
rem ====================================================================
rem	IPYGets.exeは「圧縮元フォルダのパス」を第１引数にセットして
rem	「BatPath」で指定されたバッチファイルを実行します。
rem	→「%1」以下へディレクトリ作成・ファイルコピーすると
rem	　バッチ終了後に圧縮処理を行い「TargetPath」へ出力します。
rem ====================================================================
SET DRIVE_ENV=%~1
SET IGEM_SELECT=%~7
SET FLEXIBLE_PATH=%~8
ECHO Raw files directory=[%DRIVE_ENV%]
ECHO iGEM selected=[%IGEM_SELECT%]
ECHO Flexible directory=[%FLEXIBLE_PATH%]

rem 保存レベル別ディレクトリ
SET DIR_LV_0=D:\LinkDir\Lv0
SET DIR_LV_1=D:\LinkDir\Lv1
SET DIR_LV_2=D:\LinkDir\Lv2
SET DIR_LV_3=D:\LinkDir\Lv3
SET DIR_LV_4=D:\LinkDir\Lv4
SET DIR_LV_5=D:\LinkDir\Lv5
SET DIR_LV_6=D:\LinkDir\Lv6
SET DIR_LV_7=D:\LinkDir\Lv7
SET DIR_LV_8=D:\LinkDir\Lv8
SET DIR_LV_9=D:\LinkDir\Lv9
SET DIR_LV_10=D:\LinkDir\Lv10
SET DIR_LV_11=D:\LinkDir\Lv11
SET DIR_LV_12=D:\LinkDir\Lv12
SET DIR_LV_13=D:\LinkDir\Lv13
SET DIR_LV_14=D:\LinkDir\Lv14

rem ====================================================================
rem	IPYGets.exeは、「BatPath」で指定されたバッチファイルのある
rem	ディレクトリをPATHに追加してから、バッチファイルを実行します。
rem	→バッチファイルと同じディレクトリにあるexeファイルは
rem	　新たにPATH設定を行わずに、ファイル名だけの記述で実行可能です。
rem ====================================================================
rem SET OLDPATH=%PATH%
rem SET PATH=%PATH%;%DRIVE_ENV%

rem ====================================================================
rem	IPYGets.exeは、%2～%6にログ選択状態をセットします
rem	*:選択	-:非選択
rem	%2:デバイスデータ
rem	%3:マシンデータ
rem	%4:装置ログ
rem	%5:ホスト通信データ
rem	%6:デバッグ情報データ
rem ====================================================================
if "%2"=="*" (
call :DevDat
)

if "%3"=="*" (
call :MacDat
)

if "%4"=="*" (
call :MacLog
)

if "%5"=="*" (
call :ComDat
)

if "%6"=="*" (
call :DbgDat
)

exit 0

rem ====================================================================
:DevDat
rem ◎ﾃﾞﾊﾞｲｽﾃﾞｰﾀ *.dfd,*.clnのみ全ﾃﾞｰﾀｺﾋﾟｰ(*.aluはｻｲｽﾞ大の為､取得しない)
echo alu > ex.txt
xcopy /S /I /EXCLUDE:ex.txt C:\Disco\6000\CVer\360\dev\*.* %DRIVE_ENV%dev\
del ex.txt
exit /b

rem ====================================================================
:MacDat
rem ◎dataフォルダ
xcopy /I c:\disco\6000\cver\360\data\*.* %DRIVE_ENV%data\
exit /b

rem ====================================================================
:MacLog
rem ◎LOG002.accdb
xcopy /I c:\disco\6000\cver\360\bin\LOG002.accdb %DRIVE_ENV%ProcessLog\
IF EXIST %DIR_LV_1%\ProcessLog\LOG002.accdb xcopy /I %DIR_LV_1%\ProcessLog\LOG002.accdb %DRIVE_ENV%ProcessLog\
C:\disco\6000\cver\360\bin\AccdbToText.exe -D%DRIVE_ENV%ProcessLog\LOG002.accdb -O"%DRIVE_ENV%ProcessLog\MASTER TABLE.txt"
exit /b

rem ====================================================================
:ComDat
rem ◎share
xcopy /I c:\disco\6000\cver\360\share\*.* %DRIVE_ENV%share\

rem ◎iGEM share
IF /i {%IGEM_SELECT%}=={} (GOTO :IGEM_SHARE_END)
IF /i {%IGEM_SELECT%}=={NO} (GOTO :IGEM_SHARE_END)
xcopy /I C:\disco\6000\cver\360\share\igem\*.* %DRIVE_ENV%iGEMShare\
:IGEM_SHARE_END

IF /i {%IGEM_SELECT%}=={YES} (GOTO :IGEM_LOG)

rem ◎Slog,Glog:全部
IF EXIST c:\temp\SLog*.txt xcopy /I c:\temp\SLog*.txt %DRIVE_ENV%Slog\
IF EXIST c:\temp\GLog*.txt xcopy /I c:\temp\GLog*.txt %DRIVE_ENV%Glog\

GOTO COMLOG_END

:IGEM_LOG
rem ◎iGEMCommLog,iGEMEquipLog
rem ・過去ログ
IF EXIST C:\disco\6000\cver\360\log\iGEMLog\Archive\*_*_*.* xcopy /I C:\disco\6000\cver\360\log\iGEMLog\Archive\*_*_*.* %DRIVE_ENV%iGEMCommLog\
IF EXIST C:\disco\6000\cver\360\log\iGEMEquipLog\Archive\*_*_*.* xcopy /I C:\disco\6000\cver\360\log\iGEMEquipLog\Archive\*_*_*.* %DRIVE_ENV%iGEMEquipLog\
rem ・最新ログ
IF EXIST C:\disco\6000\cver\360\log\iGEMLog\Latest\iGEMLOG.bin xcopy /I C:\disco\6000\cver\360\log\iGEMLog\Latest\iGEMLOG.bin %DRIVE_ENV%iGEMCommLog\
IF EXIST C:\disco\6000\cver\360\log\iGEMEquipLog\Latest\iGEMEQPLOG.bin xcopy /I C:\disco\6000\cver\360\log\iGEMEquipLog\Latest\iGEMEQPLOG.bin %DRIVE_ENV%iGEMEquipLog\

:COMLOG_END

exit /b

rem ====================================================================
:DbgDat
rem ◎ファイル更新日時一覧
dir c:\disco\6000\cver\360 /s > %DRIVE_ENV%dir360.txt

rem ◎カーフチェック画像
rem ・全部
rem IF EXIST D:\BMPS xcopy /e D:\BMPS  %DRIVE_ENV%\BMPS\

rem ・最新の一枚
if not exist %FLEXIBLE_PATH%\BMPS goto KERF_END
set LASTDIR=NULL
set LASTFILE=NULL
for /f %%d in ('dir %FLEXIBLE_PATH%\BMPS /b /ad /od') do set LASTDIR=%%d
if %LASTDIR%==NULL goto KERF_END
for /f %%f in ('dir %FLEXIBLE_PATH%\BMPS\%LASTDIR%\*.bmp /b /od') do set LASTFILE=%%f
if %LASTFILE%==NULL goto KERF_END
xcopy /I %FLEXIBLE_PATH%\BMPS\%LASTDIR%\%LASTFILE% %DRIVE_ENV%BMPS\%LASTDIR%\
xcopy /I %FLEXIBLE_PATH%\BMPS\%LASTDIR%\%LASTDIR%.csv %DRIVE_ENV%BMPS\%LASTDIR%\
:KERF_END

rem 何か画像
rem 全部
set DIR_ETC_BMPS=ETC_BMPS
if not exist %FLEXIBLE_PATH%\%DIR_ETC_BMPS% goto ETC_BMPS_END
IF EXIST %FLEXIBLE_PATH%\%DIR_ETC_BMPS% xcopy /e /Y %FLEXIBLE_PATH%\%DIR_ETC_BMPS%  %DRIVE_ENV%\%DIR_ETC_BMPS%\
:ETC_BMPS_END

rem ◎NowなVmBackup.txt､
rem ◎EMO､ｼｽﾃﾑｲﾆｼｬﾙ､POFFにより保存されたVmBackup.txt格納ﾌｫﾙﾀﾞ､
rem ◎Socklog.txtを既存のVMBackUp.batにて一気に取ります｡
mkdir %DRIVE_ENV%\VmBackup
call VMBackUp.bat "%DRIVE_ENV%\VmBackup" "%FLEXIBLE_PATH%"

rem ◎Dr.Watson
MachineDetect.exe OS_TYPE
IF ERRORLEVEL 3 GOTO WIN10
IF ERRORLEVEL 2 GOTO WIN7
IF ERRORLEVEL 1 GOTO XP
GOTO NT

:WIN10
:WIN7
rem ・全部
xcopy /I /D /Y D:\CrashDumps\*.dmp %FD_BAT_DRV%\CrashDumps\.
xcopy /I /D /Y %LOCALAPPDATA%\CrashDumps\*.dmp %DRIVE_ENV%\CrashDumps\.
rem ・最新の1ファイル
rem set LASTDMP=NULL
rem for /f %%f in ('dir %LOCALAPPDATA%\CrashDumps\*.dmp /b /od') do set LASTDMP=%%f
rem if %LASTDMP%==NULL GOTO WATSON_END
rem xcopy /I %LOCALAPPDATA%\CrashDumps\%LASTDMP% %DRIVE_ENV%\CrashDumps\
GOTO WATSON_END
:XP
xcopy "C:\Documents and Settings\All Users\Application Data\Microsoft\Dr Watson\drwtsn32.log" %DRIVE_ENV%DrWatson\
GOTO WATSON_END

:NT
rem ECHO Check this PC type...
MachineDetect.exe PC_TYPE
IF ERRORLEVEL 0 GOTO PC_1G
GOTO PC_NOT_1G
:PC_1G
xcopy C:\drwtsn32.log %DRIVE_ENV%DrWatson\
xcopy C:\drwtsnSv.log %DRIVE_ENV%DrWatson\
GOTO WATSON_END

:PC_NOT_1G
xcopy C:\winnt\drwtsn32.log %DRIVE_ENV%DrWatson\

:WATSON_END

rem ◎ｱﾝﾁｳｨﾙｽは以下にﾛｸﾞﾃﾞｰﾀを格納します｡
IF EXIST C:\DiscoAntiVirus\log\davevent.mdb xcopy /I C:\DiscoAntiVirus\log\davevent.mdb %DRIVE_ENV%DiscoAntiVirus\log\

rem ◎ｵｰﾄﾃﾞﾊﾞｯｸﾞｽｸﾘﾌﾟﾄ
if not exist C:\Disco\6000\CVer\360\script\ goto AUTO_DEBUG_END
xcopy /I C:\Disco\6000\CVer\360\script\*.* %DRIVE_ENV%script\
:AUTO_DEBUG_END

rem ◎ﾄﾞﾚｽﾃﾞｰﾀ
xcopy /I C:\Disco\6000\CVer\360\drs\*.* %DRIVE_ENV%drs\

rem ◎ﾌﾟﾘｶｯﾄﾃﾞｰﾀ
xcopy /I C:\Disco\6000\CVer\360\pre\*.* %DRIVE_ENV%pre\

rem ◎端面修正ﾃﾞｰﾀ
xcopy /I C:\Disco\6000\CVer\360\fdrs\*.* %DRIVE_ENV%fdrs\

rem ◎BBDﾛｸﾞﾃﾞｰﾀ
SET BBDLogPath=NULL
for /f "tokens=1,2,3*" %%a in ('sl LCL_BBD_LOG_PATH') do set BBDLogPath=%%c
IF %BBDLogPath%==NULL GOTO BBD_END
IF EXIST %BBDLogPath%*.* xcopy /I %BBDLogPath%*.* %DRIVE_ENV%BLD\
:BBD_END

rem ◎ｽﾋﾟﾝﾅ軸ﾄﾙｸ診断
mkdir %DRIVE_ENV%\trq
xcopy /I D:\TEMP\SpinnerTorque.csv %DRIVE_ENV%trq\

rem ◎自己診断(軸ﾄﾙｸ診断、ｽｹｰﾙ汚れ診断)
mkdir %DRIVE_ENV%\SelfDiag\Axis
xcopy /I/S/E D:\TEMP\SELFDIAG\AXIS\* %DRIVE_ENV%SelfDiag\Axis\

rem ◎輸送振動
mkdir %DRIVE_ENV%\TransVib
xcopy /I %FLEXIBLE_PATH%\TransVib\TVLOG* %DRIVE_ENV%TransVib\

rem  ◎カーネルログ取得
xcopy /I C:\temp\DecosKernel.log %DRIVE_ENV%kernellog\

rem ◎Disco878Mgr
IF EXIST C:\temp\Disco878Mgr.log xcopy /I C:\temp\Disco878Mgr.log %DRIVE_ENV%VmBackup\
IF EXIST C:\temp\_Disco878Mgr.log xcopy /I C:\temp\_Disco878Mgr.log %DRIVE_ENV%VmBackup\
IF EXIST C:\temp\Senh.log xcopy /I C:\temp\Senh.log %DRIVE_ENV%VmBackup\

rem ◎AvalData
mkdir %DRIVE_ENV%\AvalData
xcopy /I %DIR_LV_1%\AvalData\*.* %DRIVE_ENV%AvalData\
mkdir %DRIVE_ENV%\AvalDataBackUp
xcopy /I %DIR_LV_1%\AvalDataBackUp\*.* %DRIVE_ENV%AvalDataBackUp\

rem ◎RtexDumpMemory
xcopy /I D:\rtexdump.* %DRIVE_ENV%RtexLog\

rem WindowsDefender情報
CALL WD_GetVersion.bat
IF EXIST C:\temp\WD_Version.log xcopy /I C:\temp\WD_Version.log %DRIVE_ENV%VmBackup\


exit /b
