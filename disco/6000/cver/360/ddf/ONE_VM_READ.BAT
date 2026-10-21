echo off
rem	--------------------------------------------------------------------------------------
rem 	ファイルから１個のＶＭ変数だけを読み出すバッチ
rem 	引数は２個または３個です
rem			３個の場合
rem 			%1	: 	データ元	指定ドライブレター	例：B:\
rem				%2	:	データ元	パスとファイル名	例：DATA\AXIS_PARA.DAT
rem				%3	:	読み込みVM名					例：X_PARA_DATA , T_PARA_DATA_NSK
rem			２個の場合
rem				%1	:	データ元パスとファイル名		例：DATA\AXIS_PARA.DAT
rem				%2	:	読み込みVM名 					例：T_PARA_DATA_NSK
rem	--------------------------------------------------------------------------------------
if "%1" == "" goto error
if "%2" == "" goto error
if "%3" == "" goto TwoPara

:ThreePara
set FD_BAT_DRV=%1
set FILE_PATH=%2
set VM_NAME=%3
goto start

:TwoPara
set FD_BAT_DRV=B:\
MachineDetect INSTALLDRV
IF ERRORLEVEL 1 SET FD_BAT_DRV=A:\
set FILE_PATH=%1
set VM_NAME=%2

:start
cls
echo\
echo\
echo\
echo\
echo\
echo\
echo                Now restore data...
echo\
echo\
echo\


echo vmname	= "%VM_NAME%"
echo path = "%FD_BAT_DRV%%FILE_PATH%"

rem にバックアップ済みのＦＤ内のﾃﾞｰﾀをset
DM 0 R "%FD_BAT_DRV%%FILE_PATH%" "%VM_NAME%" -1 "%VM_NAME%" -1

rem --読み込み後、いっぺんに書き込めるよう仕様のため、バッチは止めません。 ----------------------
rem ENTERで確定を促すようにするなら、以下を有効にしてください。
rem cls
rem ECHO\
rem ECHO\
rem ECHO\
rem ECHO\
rem ECHO\
rem ECHO\
rem ECHO\
rem ECHO\
rem ECHO\
rem ECHO                "%VM_NAME%" Loaded.
rem ECHO\
rem ECHO\
rem ECHO\
rem PAUSE > NUL
goto end
rem --------------------------------------------------------------------------------------------

:error
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO\
ECHO                !!!  PARAMETER NUMBER ERROR  !!!
ECHO\
ECHO\
ECHO\
PAUSE > NUL
:end
